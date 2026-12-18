//
//  CaseMoneyModel.swift
//  Kalsmritikosh
//
//  Smart-map S7 (docs/IME_Full_Smart_Map_Implementation_TODO_2026-11-08.md §15 MONEY; plan §8; schema v183). The case's
//  canonical financial records — accounts, who holds or controls them over time, statements, and money records (movements,
//  invoices, claims, balances, allegations, estimates, assets, statement rows) — over the ONE case file repository and its
//  savepoint. The same records appear in the money, people, time and question views (CaseMapProjector reads this ledger).
//  Nothing here calls a model or the network, and nothing here decides anything about a person.
//
//  The arithmetic is the schedule's (FAMoney): exact Decimal, the raw text kept beside the value, per currency, never mixed.
//  • Classification (MONEY-03): only a classified MOVEMENT enters a paid, received or returned figure. An invoice, claim,
//    balance, reserve, quotation, allegation, estimate or asset is a mention of money; an unclassified amount is a candidate.
//  • Identity (MONEY-04): records of one real payment — a statement row and the same payment in a report, or a byte-identical
//    copy — are one transaction, every occurrence kept. Rule: different days are different payments, and so are rows of one
//    statement (checked first: instalments under one invoice reference, or two "NEFT" rows, are separate); then the same
//    reference (on the same day, or a day missing) is the same payment, whoever the parties are written as; different references are different
//    payments; other rows of one document are different payments; anything else (a day or reference missing) is a
//    CANDIDATE: counted once and flagged with what the total would be if they were separate, until a person confirms (same)
//    or splits (distinct) it — and a person's "same" joins records whatever their parties. Equal amounts alone never merge
//    two payments that the rule can tell apart.
//  • Outcomes (MONEY-05): gross paid, received, returned, fees, outstanding and disputed are separate figures, each with its
//    contributing records. Net outflow = gross paid + fees − returned, and it is never called a loss.
//  • Paths (MONEY-06): parties are matched through the accounts' recorded holders (ownership), else the account, else — said
//    so — the written name. A payment by a party that had received scheduled money earlier is an onward hop (shown, not added);
//    received the same day or on an unknown day, it is a POSSIBLE onward hop (not added either; flagged, as candidates are);
//    a transfer between accounts is internal (shown, not added), flagged when the accounts' recorded holders differ.
//  • Statements (MONEY-07): per account, period and currency; rows imported from the statement; records of the account in the
//    period that are not on the statement, movements no statement covers, and gaps between statements are listed. A statement
//    is "reconciled" only with nothing unresolved, nothing unmatched and no difference.
//  • Conversion (MONEY-08): only with a recorded rate (rate, source, date, method), shown beside the original-currency figures,
//    and marked partial when a currency has no rate. Nothing is converted silently.
//  • Ownership and control (MONEY-09): dated, sourced assertions (holder, signatory, direct/indirect owner, controller,
//    beneficial owner). Holding or controlling an account says nothing about authorising a payment or being liable for it.
//  • Gaps (MONEY-11): one proposed request per account and missing period (statement copies count once), never a storm.
//

import Foundation
import os

// MARK: - Vocabulary

public nonisolated enum CaseMoneyKind: String, Sendable, CaseIterable, Codable, Identifiable {
    case unclassified
    case payment, receipt, transfer, refund, reversal, fee
    case invoice, claim, reserve, balance, quotation, allegation, estimate, asset
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .asset: return "Asset (not a movement)"
        default: return faKind?.label ?? rawValue
        }
    }
    /// The schedule's kind (the same arithmetic); nil for an asset, which the schedule has no row for.
    public var faKind: FAKind? { FAKind(rawValue: rawValue) }
    public var isMovement: Bool { faKind?.isMovement ?? false }
    /// An amount someone is owed (an invoice or claim) that a movement can settle.
    public var isReceivable: Bool { self == .invoice || self == .claim }
}

public nonisolated enum CaseMoneyRelation: String, Sendable, CaseIterable, Codable, Identifiable {
    case holder, jointHolder, signatory, directOwner, indirectOwner, controller, beneficialOwner
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .holder: return "Account holder"
        case .jointHolder: return "Joint account holder"
        case .signatory: return "Authorised signatory (as stated)"
        case .directOwner: return "Direct owner"
        case .indirectOwner: return "Indirect owner"
        case .controller: return "Controls (as stated)"
        case .beneficialOwner: return "Beneficial owner (as asserted)"
        }
    }
    /// Whose money the account is, for matching parties (MONEY-06): its holders.
    var definesParty: Bool { self == .holder || self == .jointHolder }
    /// Said wherever the relationship is shown.
    public static let impliesNothing = "Holding, signing for, owning or controlling an account is a relationship to it. It does not by itself mean authorising any payment from it, or being liable for one."
}

public nonisolated enum CaseMoneyBasis: String, Sendable, CaseIterable, Codable {
    case source, supplied, investigatorNote
    public var label: String {
        switch self {
        case .source: return "From a source in the case"
        case .supplied: return "Supplied — not checked against a source"
        case .investigatorNote: return "Investigator's note — not from a source"
        }
    }
}

// MARK: - Records

public nonisolated struct CaseMoneyAccount: Identifiable, Sendable, Equatable, Hashable {
    public let id: UUID
    public let identifier: String
    public let identifierKey: String
    public let institution: String?
    public let label: String?
    public let currency: String?
    public let sourceVersionID: UUID?
    public let quote: String?
    public let recordedBy: String
    public let recordedAt: Date
    public let withdrawnAt: Date?
    public var isActive: Bool { withdrawnAt == nil }
    public var title: String { "Account \(identifier)" + (institution.map { " — \($0)" } ?? "") + (label.map { " (\($0))" } ?? "") }

    /// "#2210", "A/c 2210", "2210" → "2210"; the institution (lower-cased) keeps two banks' equal numbers apart.
    public static func key(_ identifier: String, institution: String?) -> String {
        var k = identifier.lowercased().replacingOccurrences(of: #"\b(a/c|acct\.?|account( no\.?| number)?)\b"#, with: "", options: .regularExpression)
        k = k.filter { $0.isLetter || $0.isNumber }
        let inst = (institution ?? "").lowercased().filter { $0.isLetter || $0.isNumber }
        return inst.isEmpty ? k : "\(k)@\(inst)"
    }
}

public nonisolated struct CaseMoneyOwnership: Identifiable, Sendable, Equatable, Hashable {
    public let id: UUID
    public let accountID: UUID
    public let holderPersonID: UUID?
    public let holderName: String
    public let relation: CaseMoneyRelation
    public let share: String?
    public let via: String?
    public let validFrom: Date?
    public let validTo: Date?
    public let validText: String?
    public let basis: CaseMoneyBasis
    public let sourceVersionID: UUID?
    public let quote: String?
    public let suppliedBy: String?
    public let recordedBy: String
    public let recordedAt: Date
    public let withdrawnAt: Date?
    public var isActive: Bool { withdrawnAt == nil }
    /// Whether the assertion holds on `day`: true inside its period, false outside it, nil when the period is not recorded.
    /// Deep dive batch 3 — compared as UTC calendar days (yyyy-MM-dd, the money ledger's days), so a period recorded with a
    /// time of day still holds on its first and last day.
    public func holds(on day: Date?) -> Bool? {
        holds(onDay: day.map(CaseMoneyLedger.day))
    }
    /// The same check for a day written yyyy-MM-dd.
    public func holds(onDay day: String?) -> Bool? {
        guard let day, validFrom != nil || validTo != nil else { return nil }
        if let f = validFrom, day < CaseMoneyLedger.day(f) { return false }
        if let t = validTo, day > CaseMoneyLedger.day(t) { return false }
        return true
    }
    public var period: String {
        if validFrom == nil && validTo == nil { return validText.map { "“\($0)”" } ?? "period not recorded" }
        let f = { (d: Date?) in d.map { CaseMoneyLedger.day($0) } ?? "…" }
        return "\(f(validFrom)) – \(f(validTo))" + (validText.map { " (“\($0)”)" } ?? "")
    }
    public var line: String {
        var s = "\(relation.label): \(holderName)"
        if let share { s += " (\(share))" }
        if let via { s += " through \(via)" }
        s += " — \(period) — \(basis.label)"
        if basis == .supplied, let suppliedBy { s += " by \(suppliedBy)" }
        if let quote { s += ": “\(quote)”" }
        return s
    }
}

public nonisolated struct CaseMoneyStatement: Identifiable, Sendable, Equatable, Hashable {
    public let id: UUID
    public let accountID: UUID
    public let periodStart: String
    public let periodEnd: String
    public let opening: String?
    public let closing: String?
    public let currency: String
    public let sourceVersionID: UUID?
    public let sourceName: String?
    public let recordedBy: String
    public let recordedAt: Date
    public let withdrawnAt: Date?
    public var isActive: Bool { withdrawnAt == nil }
    /// Copies of one statement (same account, period and currency) count as one (MONEY-11).
    public var periodKey: String { "\(accountID.uuidString.lowercased())|\(periodStart)|\(periodEnd)|\(currency)" }
}

public nonisolated struct CaseMoneyRecord: Identifiable, Sendable, Equatable, Hashable {
    public let id: UUID
    public let kind: CaseMoneyKind
    /// The amount exactly as written.
    public let amountText: String
    /// The exact value, nil when it could not be read without guessing.
    public let amount: Decimal?
    /// How the value was read ("as written", "2.5 lakh read as …", "written in words …").
    public let amountBasis: String
    /// ISO code, "$" (dollar, which one not stated) or "" (not stated).
    public let currency: String
    /// yyyy-MM-dd, when the day is known.
    public let date: String?
    public let dateText: String?
    public let reference: String?
    public let payerAccountID: UUID?
    public let payeeAccountID: UUID?
    public let payerName: String?
    public let payeeName: String?
    public let description: String?
    public let settlesRecordID: UUID?
    public let statementID: UUID?
    public let statementRow: Int?
    public let amendsRecordID: UUID?
    public let amendReason: String?
    public let sourceVersionID: UUID?
    public let blockID: UUID?
    public let quote: String?
    public let sourceName: String?
    public let disputedBy: String?
    public let disputedAt: Date?
    public let disputeNote: String?
    public let recordedBy: String
    public let recordedAt: Date
    public let withdrawnAt: Date?
    public var isActive: Bool { withdrawnAt == nil }
    public var isDisputed: Bool { disputedAt != nil }
    public var display: String { display(locale: nil) }
    /// Owner 2026-12-18 — the amount in a case's number conventions (nil: the fixed form); its own currency, never converted.
    public func display(locale: Locale?) -> String {
        guard let amount else { return "\(amountText) (amount not readable)" }
        return "\(FAMoney.label(currency)) \(FAMoney.format(amount, currency: currency, locale: locale))"
    }
    /// Where it comes from, always stated.
    public var provenance: String {
        var parts: [String] = []
        if let s = sourceName { parts.append(s) } else if let v = sourceVersionID { parts.append("source version \(v.uuidString.prefix(8))") }
        if let r = statementRow { parts.append("statement row \(r)") }
        if let q = quote { parts.append("“\(q)”") }
        return parts.isEmpty ? "No source recorded (investigator's entry)" : parts.joined(separator: " — ")
    }
}

/// A person's recorded answer about two records that may be one payment (MONEY-04). Append-only; the latest for a pair counts.
public nonisolated struct CaseMoneyIdentityDecision: Identifiable, Sendable, Equatable, Hashable {
    public enum Decision: String, Sendable, CaseIterable, Codable { case sameTransaction, distinct }
    public let id: UUID
    public let recordA: UUID
    public let recordB: UUID
    public let decision: Decision
    public let reason: String
    public let decidedBy: String
    public let decidedAt: Date
}

/// A recorded exchange rate (MONEY-08): 1 unit of `from` = `rate` units of `to`, from a named source, on a date, by a method.
public nonisolated struct CaseMoneyConversion: Identifiable, Sendable, Equatable, Hashable {
    public let id: UUID
    public let from: String
    public let to: String
    public let rate: Decimal
    public let rateText: String
    public let rateDate: String
    public let rateSource: String
    public let method: String
    public let recordedBy: String
    public let recordedAt: Date
    public let withdrawnAt: Date?
    public var isActive: Bool { withdrawnAt == nil }
    public var line: String { "1 \(from) = \(rateText) \(to) (\(rateSource), \(rateDate), \(method))" }
}

/// A proposed request for missing financial material (MONEY-11): one per account and period, however often it is found.
public nonisolated struct CaseMoneyGapProposal: Identifiable, Sendable, Equatable, Hashable {
    public enum Kind: String, Sendable, CaseIterable, Codable { case missingStatement, uncoveredMovements, unreconciledStatement }
    public enum State: String, Sendable, CaseIterable, Codable { case proposed, accepted, dismissed }
    public let id: UUID
    public let key: String
    public let kind: Kind
    public let accountID: UUID?
    public let periodStart: String
    public let periodEnd: String
    public let deliverable: String
    public let reason: String
    public let state: State
    public let taskID: UUID?
    public let decidedBy: String?
    public let decidedAt: Date?
    public let decisionReason: String?
}

// MARK: - The ledger (pure)

/// Persona walk 2026-12-07 (the forensic accountant) — who paid whom: every counted payment once (as the figures count it),
/// grouped by payer, payee and currency. Currencies are never added together.
public nonisolated struct CaseMoneyFlow: Identifiable, Sendable, Equatable, Hashable {
    public var id: String { key }
    let key: String
    public let payer: String
    public let payee: String
    public let currency: String
    public let total: Decimal
    public let payments: Int
    /// Every record of every payment in the flow.
    public let records: [UUID]
    public var text: String { "\(FAMoney.label(currency)) \(FAMoney.format(total, currency: currency))" }
    public var line: String {
        let amount = text
        return String(localized: "\(payer) → \(payee): \(amount) — \(payments) payments", bundle: L10n.bundle, comment: "Who paid whom; arguments: payer, payee, the amount, the number of payments")
    }
}


/// One real payment and every record of it.
public nonisolated struct CaseMoneyTransaction: Identifiable, Sendable, Equatable, Hashable {
    public enum Basis: String, Sendable, Hashable {
        case single, reference, decision
        /// Records counted once although nothing tells whether they are one payment or several (a day or reference missing).
        case unresolved
        public var label: String {
            switch self {
            case .single: return "One record"
            case .reference: return "Same reference — one payment recorded in several places"
            case .decision: return "Recorded as one payment by a person"
            case .unresolved: return "Counted once, but it may be several payments (a day or reference is missing) — confirm or split it"
            }
        }
    }
    public var id: UUID { records[0].id }
    public let records: [CaseMoneyRecord]
    public let basis: Basis
    /// How many of its records joined it only as look-alikes (each could be a separate payment).
    public var uncertain = 0
    public var primary: CaseMoneyRecord { records[0] }
    public var kind: CaseMoneyKind { primary.kind }
    public var amount: Decimal { primary.amount?.magnitude ?? 0 }
    public var currency: String { primary.currency }
    /// The earliest known day of any of its records.
    public var date: String? { records.compactMap(\.date).min() }
    public var recordIDs: [UUID] { records.map(\.id) }
}

/// A figure and the records it is made of.
public nonisolated struct CaseMoneyFigure: Sendable, Equatable, Hashable {
    public var amount = Decimal(0)
    public var records: [UUID] = []
    public var transactions = 0
    mutating func add(_ t: CaseMoneyTransaction) { amount += t.amount; records += t.recordIDs; transactions += 1 }
    mutating func add(_ r: CaseMoneyRecord, _ v: Decimal) { amount += v; records.append(r.id); transactions += 1 }
}

/// MONEY-05 — the separate outcomes in one currency.
public nonisolated struct CaseMoneyOutcome: Sendable, Equatable {
    public let currency: String
    public var grossPaid = CaseMoneyFigure()
    public var received = CaseMoneyFigure()
    public var returned = CaseMoneyFigure()
    public var fees = CaseMoneyFigure()
    public var onward = CaseMoneyFigure()
    /// The part of `onward` that is only POSSIBLY a hop: the payer received scheduled money the same day or on an unknown
    /// day, so which came first is not known (deep dive batch 3). Not added to gross paid; flagged in the warnings.
    public var possibleOnward = CaseMoneyFigure()
    public var internalTransfers = CaseMoneyFigure()
    public var outstanding = CaseMoneyFigure()
    public var disputed = CaseMoneyFigure()
    /// gross paid + fees − returned.
    public var netOutflow: Decimal { grossPaid.amount + fees.amount - returned.amount }
    /// What a total would add if every unresolved candidate turned out to be separate payments.
    public var ifCandidatesSeparate = Decimal(0)
    public static let netLabel = "Net outflow (gross paid + fees − returned). It is arithmetic, not a finding that anything was lost."
}

/// MONEY-07 — one statement against the case's records.
public nonisolated struct CaseMoneyStatementCheck: Sendable, Equatable, Identifiable {
    public enum State: String, Sendable { case reconciled, difference, partial }
    public var id: UUID { statementID }
    public let statementID: UUID
    public let accountID: UUID
    public let periodStart: String
    public let periodEnd: String
    public let currency: String
    public let opening: Decimal?
    public let expectedClosing: Decimal?
    public let stated: Decimal?
    /// The statement's own rows.
    public let rows: [UUID]
    /// Records of the account in the period that are on the statement (another record of the same payment as a row).
    public let matched: [UUID]
    /// Records of the account in the period that are NOT on the statement.
    public let notOnStatement: [UUID]
    public let unresolved: [String]
    public var difference: Decimal? { unresolved.isEmpty ? expectedClosing.flatMap { e in stated.map { $0 - e } } : nil }
    public var state: State {
        if !unresolved.isEmpty || !notOnStatement.isEmpty || difference == nil { return .partial }
        return difference == 0 ? .reconciled : .difference
    }
    public var label: String {
        switch state {
        case .reconciled:
            return String(localized: "Reconciles: opening + money in − money out equals the stated closing balance, and every record of the account in the period is on the statement.", bundle: L10n.bundle)
        case .difference:
            let amount = ExportDateStyle.money(difference ?? 0, currency: currency)
            return String(localized: "Does not reconcile: \(amount) unexplained. A difference is a gap in the records or the statement — not, by itself, a loss.", bundle: L10n.bundle, comment: "Statement check; the argument is the unexplained amount")
        case .partial:
            var reasons = unresolved
            if !notOnStatement.isEmpty {
                let count = notOnStatement.count
                reasons.append(String(localized: "\(count) records of the account in this period are not on the statement", bundle: L10n.bundle, comment: "Statement check, one reason in a list; the argument is a number of records"))
            }
            let list = reasons.joined(separator: "; ")
            return String(localized: "Not reconciled — partial: \(list)", bundle: L10n.bundle, comment: "Statement check; the argument is a list of reasons")
        }
    }
}

public nonisolated struct CaseMoneyConvertedTotal: Sendable, Equatable {
    public struct Part: Sendable, Equatable { public let currency: String; public let original: Decimal; public let converted: Decimal; public let conversion: CaseMoneyConversion }
    public let target: String
    public let figure: String
    public let parts: [Part]
    /// Currencies with no recorded rate to the target (left out, so the converted total is partial).
    public let notConverted: [String]
    public var total: Decimal { parts.reduce(Decimal(0)) { $0 + $1.converted } }
    public var isPartial: Bool { !notConverted.isEmpty }
    public var label: String {
        var s = "\(figure) converted to \(target): \(FAMoney.format(total, currency: target))"
        s += parts.isEmpty ? "" : " — " + parts.map { "\(FAMoney.label($0.currency)) \(FAMoney.format($0.original, currency: $0.currency)) at \($0.conversion.line)" }.joined(separator: "; ")
        if isPartial { s += ". Partial: no rate recorded for \(notConverted.map(FAMoney.label).joined(separator: ", ")), left out." }
        return s + " The original-currency figures stay the record; this is a conversion beside them."
    }
}

public nonisolated struct CaseMoneyLedger: Sendable, Equatable {
    public var caseID: UUID
    public var accounts: [CaseMoneyAccount] = []
    public var ownership: [CaseMoneyOwnership] = []
    public var statements: [CaseMoneyStatement] = []
    public var records: [CaseMoneyRecord] = []
    public var decisions: [CaseMoneyIdentityDecision] = []
    public var conversions: [CaseMoneyConversion] = []
    public var proposals: [CaseMoneyGapProposal] = []
    /// v228 (owner audit 2026-12-08, A6) — who approved a payment or a decision of the case, with its source.
    public var approvals: [CaseApproval] = []
    /// The page (or other place) of each approval's quoted passage, in words ("p. 4"), keyed by the passage.
    public var approvalPlaces: [UUID: String] = [:]
    /// Investigator's run 2026-12-16: records Auto-fill added outside bank statements (an amount the AI or a rule found in a
    /// narrative, an AI-given kind) that no person has accepted yet. They are listed, never in a figure: an 18,000 from a
    /// closed earlier case was counted as a payment of the case and the exported net outflow was wrong. Statement rows
    /// (column-exact bank data) count as before. Filled by `moneyLedger(caseID:)` from the Auto-fill run log.
    public var awaitingReview: Set<UUID> = []
    public init(caseID: UUID) { self.caseID = caseID }

    static let dayFormatter: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd"; return f
    }()
    static func day(_ d: Date) -> String { dayFormatter.string(from: d) }
    /// A day written exactly yyyy-MM-dd that is a calendar day (deep dive batch 3: the formatter alone accepted "2026-3-5"
    /// and "26-03-05" — year 26 — while the raw text was stored). Round trip: the day it reads back as must be the text.
    static func date(_ s: String) -> Date? {
        guard s.wholeMatch(of: /[0-9]{4}-[0-9]{2}-[0-9]{2}/) != nil, let d = dayFormatter.date(from: s), day(d) == s else { return nil }
        return d
    }
    /// A Gregorian calendar in UTC — the zone the ledger's days are stored in (day arithmetic in this Mac's zone moved a day
    /// across a daylight-saving change).
    static var utcCalendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC") ?? c.timeZone
        return c
    }

    public func account(_ id: UUID?) -> CaseMoneyAccount? { id.flatMap { i in accounts.first { $0.id == i } } }
    public func record(_ id: UUID) -> CaseMoneyRecord? { records.first { $0.id == id } }

    /// Records replaced by an active amendment (kept, inspectable, not counted).
    public var amended: Set<UUID> { Set(records.filter(\.isActive).compactMap(\.amendsRecordID)) }
    /// Active records that are not replaced by an amendment.
    public var current: [CaseMoneyRecord] {
        let replaced = amended
        return records.filter { $0.isActive && !replaced.contains($0.id) }
    }
    /// The records that enter the figures: `current` less those auto-filled and awaiting review.
    public var counted: [CaseMoneyRecord] { awaitingReview.isEmpty ? current : current.filter { !awaitingReview.contains($0.id) } }
    /// The auto-filled records awaiting review (shown apart from the figures).
    public var awaitingReviewRecords: [CaseMoneyRecord] { current.filter { awaitingReview.contains($0.id) } }
    public var unclassified: [CaseMoneyRecord] { current.filter { $0.kind == .unclassified } }
    public var mentions: [CaseMoneyRecord] { current.filter { !$0.kind.isMovement && $0.kind != .unclassified } }
    public var unreadable: [CaseMoneyRecord] { current.filter { $0.kind.isMovement && $0.amount == nil } }
    public var currencyUnstated: [CaseMoneyRecord] { current.filter { $0.kind.isMovement && ($0.currency.isEmpty || $0.currency == FAMoney.ambiguousDollar) } }

    // MARK: MONEY-06 parties

    /// Whose money an account is on `day`: its recorded holders (person id, else name), else the account itself.
    public func partyKeys(account id: UUID?, name: String?, on day: String?) -> (keys: Set<String>, basis: String) {
        if let id, let acct = account(id) {
            let d = day.flatMap { Self.date($0) == nil ? nil : $0 }
            let holders = ownership.filter { $0.isActive && $0.accountID == id && $0.relation.definesParty && $0.holds(onDay: d) != false }
            if !holders.isEmpty {
                return (Set(holders.map { h in h.holderPersonID.map { "person:\($0.uuidString.lowercased())" } ?? "name:\(Self.nameKey(h.holderName))" }),
                        "the recorded holder(s) of \(acct.title)")  // l10n-exempt: internal party basis, matched by prefix, not shown
            }
            return (["account:\(id.uuidString.lowercased())"], "\(acct.title) (no holder recorded)")
        }
        guard let name, !Self.norm(name).isEmpty else { return ([], "no party recorded") }
        return (["name:\(Self.nameKey(name))"], "the written name only (no account recorded)")
    }
    static func norm(_ s: String) -> String { s.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: " ") }
    /// Names with particles, honorifics and company suffixes (FAIR6 §9, 2026-11-26): the written name's key — its name words
    /// joined, diacritics folded, honorifics, generational suffixes and legal forms aside, a comma's surname-first order read
    /// ("Mr. Sean O'Brien" = "O'Brien, Sean" = "Sean OBrien"; "Kestrova Supplies" = "KESTROVA SUPPLIES PVT LTD"). A different
    /// word is a different name.
    static func nameKey(_ s: String) -> String {
        let key = NameParts.parse(s).compact
        return key.isEmpty ? norm(s) : key
    }
    static func normRef(_ s: String?) -> String? {
        guard let s else { return nil }
        let r = s.uppercased().replacingOccurrences(of: #"^(UTR|REF|REFERENCE|CHQ|CHEQUE|NO)\b[.:#\s]*"#, with: "", options: .regularExpression).filter { $0.isLetter || $0.isNumber }
        return r.isEmpty ? nil : r
    }

    // MARK: MONEY-04 identity

    enum PairRule: Equatable { case same(CaseMoneyTransaction.Basis), distinct, candidate }

    func latestDecision(_ a: UUID, _ b: UUID) -> CaseMoneyIdentityDecision? {
        decisions.filter { ($0.recordA == a && $0.recordB == b) || ($0.recordA == b && $0.recordB == a) }.max { ($0.decidedAt, $0.id.uuidString) < ($1.decidedAt, $1.id.uuidString) }
    }

    func rule(_ a: CaseMoneyRecord, _ b: CaseMoneyRecord) -> PairRule {
        if let d = latestDecision(a.id, b.id) { return d.decision == .sameTransaction ? .same(.decision) : .distinct }
        // Deep dive batch 3 — different days and rows of one statement are checked BEFORE the reference: two instalments of
        // one invoice reference on different days, or two rows of a statement that both say "NEFT", are separate payments.
        if let da = a.date, let db = b.date, da != db { return .distinct }
        // Two rows of one statement are two entries of it, not copies of each other.
        if let sa = a.statementID, sa == b.statementID { return .distinct }
        let ra = Self.normRef(a.reference), rb = Self.normRef(b.reference)
        if let ra, let rb {
            guard ra == rb, a.currency == b.currency, a.amount?.magnitude == b.amount?.magnitude else { return .distinct }
            // The same reference (on the same day, or with a day missing on one side — a statement row and the same payment in a
            // report, the documented case of the INV-104 acceptance fixture) is the same payment.
            return .same(.reference)
        }
        // Two rows of one document are two entries of it, not copies of each other.
        if let va = a.sourceVersionID, va == b.sourceVersionID, a.blockID != b.blockID || a.blockID == nil { return .distinct }
        return .candidate
    }

    /// Movements grouped into transactions; the candidate pairs no rule or person has settled.
    public func transactions() -> (transactions: [CaseMoneyTransaction], candidates: [(UUID, UUID)]) {
        let movements = counted.filter { $0.kind.isMovement && $0.amount != nil }
        struct Key: Hashable { let kind: String; let currency: String; let amount: Decimal; let payer: Set<String>; let payee: Set<String> }
        func key(_ r: CaseMoneyRecord) -> Key {
            Key(kind: r.kind.rawValue, currency: r.currency, amount: r.amount?.magnitude ?? 0,
                payer: partyKeys(account: r.payerAccountID, name: r.payerName, on: r.date).keys,
                payee: partyKeys(account: r.payeeAccountID, name: r.payeeName, on: r.date).keys)
        }
        var out: [CaseMoneyTransaction] = []
        var candidates: [(UUID, UUID)] = []
        // Deep dive batch 3 — records are compared within buckets of the same kind, amount and parties; but one payment is
        // often written with its parties named differently ("Kestrova Supplies" / "Kestrova Supplies Pvt Ltd", or no payer).
        // So before bucketing, records that share a normalised reference, kind, currency and amount, and records a person
        // recorded as one transaction, are put in one bucket (union-find), and compared there by the same rules.
        var keyOf: [UUID: Key] = [:]
        for r in movements { keyOf[r.id] = key(r) }
        var parent: [UUID: UUID] = [:]
        for r in movements { parent[r.id] = r.id }
        func find(_ x: UUID) -> UUID {
            var x = x
            while let p = parent[x], p != x { x = p }
            return x
        }
        func union(_ a: UUID, _ b: UUID) {
            let ra = find(a), rb = find(b)
            if ra != rb { parent[rb] = ra }
        }
        for (_, rs) in Dictionary(grouping: movements, by: { keyOf[$0.id] ?? key($0) }) { for r in rs.dropFirst() { union(rs[0].id, r.id) } }
        let referenced = movements.filter { Self.normRef($0.reference) != nil }
        let byReference = Dictionary(grouping: referenced) { r in
            "\(r.kind.rawValue)|\(r.currency)|\(r.amount?.magnitude ?? 0)|\(Self.normRef(r.reference) ?? "")"
        }
        for (_, rs) in byReference { for r in rs.dropFirst() { union(rs[0].id, r.id) } }
        for d in decisions where d.decision == .sameTransaction && parent[d.recordA] != nil && parent[d.recordB] != nil {
            if latestDecision(d.recordA, d.recordB)?.decision == .sameTransaction { union(d.recordA, d.recordB) }
        }
        /// Across differently written parties, only a shared reference or a person's decision joins two records; a look-alike
        /// (no reference) is a candidate only within its own parties, as before.
        func pairRule(_ a: CaseMoneyRecord, _ b: CaseMoneyRecord) -> PairRule {
            let r = rule(a, b)
            guard r == .candidate, keyOf[a.id] != keyOf[b.id] else { return r }
            let ra = Self.normRef(a.reference)
            return ra != nil && ra == Self.normRef(b.reference) ? r : .distinct
        }
        let buckets = Dictionary(grouping: movements) { find($0.id) }
        for (_, rs) in buckets {
            let ordered = rs.sorted { ($0.date ?? "~", $0.recordedAt, $0.id.uuidString) < ($1.date ?? "~", $1.recordedAt, $1.id.uuidString) }
            var groups: [(records: [CaseMoneyRecord], basis: CaseMoneyTransaction.Basis, uncertain: Int)] = []
            for r in ordered {
                // Join the first group every member of which this record may be (never one it is distinct from).
                var joined = false
                for i in groups.indices {
                    let rules = groups[i].records.map { pairRule($0, r) }
                    if rules.contains(.distinct) { continue }
                    let decided = rules.compactMap { if case .same(let b) = $0 { return b } else { return nil } }
                    if decided.isEmpty {
                        // Only look-alike to every member: counted once, flagged, and it could be one more payment.
                        candidates.append((groups[i].records[0].id, r.id))
                        groups[i].records.append(r); groups[i].basis = .unresolved; groups[i].uncertain += 1
                    } else {
                        // The same payment as a member (by reference or a decision): any remaining doubt is about another member.
                        groups[i].records.append(r)
                        if groups[i].basis == .single { groups[i].basis = decided.contains(.decision) ? .decision : .reference }
                    }
                    joined = true
                    break
                }
                if !joined { groups.append(([r], .single, 0)) }
            }
            out += groups.map { var t = CaseMoneyTransaction(records: $0.records, basis: $0.uncertain > 0 ? .unresolved : $0.basis); t.uncertain = $0.uncertain; return t }
        }
        out.sort { ($0.date ?? "~", $0.currency, $0.primary.recordedAt, $0.id.uuidString) < ($1.date ?? "~", $1.currency, $1.primary.recordedAt, $1.id.uuidString) }
        return (out, candidates.sorted { ($0.0.uuidString, $0.1.uuidString) < ($1.0.uuidString, $1.1.uuidString) })
    }

    // MARK: MONEY-05 / MONEY-06 outcomes

    /// The separate outcomes per currency, and warnings (a transfer between different holders, parties matched by name only).
    public func outcomes() -> (byCurrency: [String: CaseMoneyOutcome], warnings: [String]) {
        let (txs, _) = transactions()
        var out: [String: CaseMoneyOutcome] = [:]
        var warnings: [String] = []
        // Who received a payment, and when (per currency), for onward hops.
        var receivedAt: [String: [(day: String, from: Set<String>)]] = [:]
        for t in txs where t.kind == .payment || t.kind == .fee {
            let from = partyKeys(account: t.primary.payerAccountID, name: t.primary.payerName, on: t.date).keys
            for k in partyKeys(account: t.primary.payeeAccountID, name: t.primary.payeeName, on: t.date).keys {
                receivedAt["\(t.currency)|\(k)", default: []].append((t.date ?? "", from))
            }
        }
        var possibleHops = 0
        var nameOnly = 0
        for t in txs {
            var o = out[t.currency] ?? CaseMoneyOutcome(currency: t.currency)
            let payer = partyKeys(account: t.primary.payerAccountID, name: t.primary.payerName, on: t.date)
            let payee = partyKeys(account: t.primary.payeeAccountID, name: t.primary.payeeName, on: t.date)
            if payer.basis.hasPrefix("the written name") || payee.basis.hasPrefix("the written name") { nameOnly += 1 }
            if t.uncertain > 0 { o.ifCandidatesSeparate += t.amount * Decimal(t.uncertain) }
            switch t.kind {
            case .transfer:
                o.internalTransfers.add(t)
                if !payer.keys.isEmpty, !payee.keys.isEmpty, payer.keys.isDisjoint(with: payee.keys), !payer.basis.hasSuffix("(no holder recorded)") {
                    let display = t.primary.display
                    let day = t.date ?? String(localized: "an unknown day", bundle: L10n.bundle, comment: "Used in: <payment> on an unknown day is classified as …")
                    warnings.append(String(localized: "\(display) on \(day) is classified as a transfer between own accounts, but the accounts' recorded holders differ — check the classification.", bundle: L10n.bundle, comment: "Money warning; arguments: the payment, its day"))
                }
            case .payment, .fee:
                let d = t.date ?? ""
                // What the payer received earlier in the currency (money coming back from this payment's payee is not a hop).
                let eligible = !payer.keys.isEmpty && payer.keys.isDisjoint(with: payee.keys)
                let receipts = eligible ? payer.keys.flatMap { receivedAt["\(t.currency)|\($0)"] ?? [] }.filter { $0.from.isDisjoint(with: payee.keys) } : []
                let before = receipts.contains { !$0.day.isEmpty && !d.isEmpty && $0.day < d }
                // Deep dive batch 3 — received the same day, or on an unknown day: possibly the same money moving on.
                let possibly = !before && receipts.contains { $0.day.isEmpty || d.isEmpty || $0.day == d }
                if before {
                    o.onward.add(t)
                } else if possibly {
                    o.onward.add(t); o.possibleOnward.add(t); possibleHops += 1
                } else if t.kind == .fee { o.fees.add(t) } else { o.grossPaid.add(t) }
            case .receipt: o.received.add(t)
            case .refund, .reversal: o.returned.add(t)
            default: break
            }
            out[t.currency] = o
        }
        // Outstanding: an invoice or claim less the movements recorded as settling it (same currency).
        // 3D kit §6.2 (CaseSettlementRule): `settlesRecordID` means "this movement pays that invoice or claim". Only a settling
        // movement (payment, receipt, transfer) reduces what is outstanding; a refund or reversal linked to an invoice names no
        // original transaction it returns, so it is not subtracted and is sent to review. More than the amount settled is a
        // lead to check (a duplicate payment, or a mislink), never a conclusion.
        var settling: [UUID: [CaseMoneyTransaction]] = [:]
        var returnsLinked = 0
        for t in txs {
            guard let target = t.records.compactMap(\.settlesRecordID).first else { continue }
            if let k = t.kind.faKind, CaseSettlementRule.settlesReceivable(k) { settling[target, default: []].append(t) } else { returnsLinked += 1 }
        }
        if returnsLinked > 0 {
            warnings.append(String(localized: "\(returnsLinked) refunds or reversals are linked to an invoice or claim. They do not settle it, and the payment they return is not identified, so they are not subtracted — check them.", bundle: L10n.bundle, comment: "Money warning; the argument is a number of records"))
        }
        for r in counted where r.kind.isReceivable {
            guard let v = r.amount?.magnitude else { continue }
            let paid = (settling[r.id] ?? []).filter { $0.currency == r.currency }.reduce(Decimal(0)) { $0 + $1.amount }
            if paid > v {
                let display = r.display
                warnings.append(String(localized: "\(display) is settled by more than its amount. Check for a duplicate payment or a wrong link; nothing is concluded.", bundle: L10n.bundle, comment: "Money warning; the argument is the invoice or claim"))
            }
            if (settling[r.id] ?? []).contains(where: { $0.currency != r.currency }) {
                let display = r.display
                warnings.append(String(localized: "\(display) is settled in part in another currency; that part is not subtracted (no conversion is applied).", bundle: L10n.bundle, comment: "Money warning; the argument is the invoice or claim"))
            }
            if v - paid > 0 {
                var o = out[r.currency] ?? CaseMoneyOutcome(currency: r.currency)
                o.outstanding.add(r, v - paid)
                out[r.currency] = o
            }
        }
        // Disputed: every disputed record, whatever its kind.
        for r in current where r.isDisputed {
            guard let v = r.amount?.magnitude else { continue }
            var o = out[r.currency] ?? CaseMoneyOutcome(currency: r.currency)
            o.disputed.add(r, v)
            out[r.currency] = o
        }
        if possibleHops > 0 {
            warnings.append(String(localized: "\(possibleHops) payments are counted as possible onward hops, not added to gross paid: the payer received scheduled money the same day or on an unknown day, so which came first is not known — check them.", bundle: L10n.bundle, comment: "Money warning; the argument is a number of payments"))
        }
        if nameOnly > 0 {
            warnings.append(String(localized: "\(nameOnly) payments are matched to their parties by the written name only (no account recorded); same name is not the same party.", bundle: L10n.bundle, comment: "Money warning; the argument is a number of payments"))
        }
        return (out, warnings)
    }

    /// Every record a figure rests on, with where each comes from (MONEY-05/10 drill-down).
    public func drill(_ figure: CaseMoneyFigure) -> [CaseMoneyRecord] { figure.records.compactMap(record) }

    // MARK: MONEY-07 statements

    public func check(_ st: CaseMoneyStatement) -> CaseMoneyStatementCheck {
        let (txs, _) = transactions()
        var unresolved: [String] = []
        let opening = st.opening.flatMap { FAMoney.read($0, currency: st.currency)?.value }
        let stated = st.closing.flatMap { FAMoney.read($0, currency: st.currency)?.value }
        if opening == nil { unresolved.append(String(localized: "the opening balance is not recorded or cannot be read", bundle: L10n.bundle, comment: "Statement check, one reason in a list")) }
        if stated == nil { unresolved.append(String(localized: "the closing balance is not recorded or cannot be read", bundle: L10n.bundle, comment: "Statement check, one reason in a list")) }
        if st.currency.isEmpty || st.currency == FAMoney.ambiguousDollar { unresolved.append(String(localized: "the statement's currency is not stated", bundle: L10n.bundle, comment: "Statement check, one reason in a list")) }
        let rows = current.filter { $0.statementID == st.id }.map(\.id)
        var bal = opening ?? 0
        var matched: [UUID] = [], notOn: [UUID] = []
        var undated = 0, otherCurrency = 0
        for t in txs {
            let outOf = t.records.contains { $0.payerAccountID == st.accountID }, into = t.records.contains { $0.payeeAccountID == st.accountID }
            guard outOf || into else { continue }
            guard let d = t.date else { undated += 1; continue }
            guard d >= st.periodStart, d <= st.periodEnd else { continue }
            guard t.currency == st.currency else { otherCurrency += 1; continue }
            if t.kind != .transfer || outOf != into { bal += into ? t.amount : -t.amount }
            let onIt = t.records.contains { $0.statementID == st.id }
            for r in t.records where r.statementID != st.id { if onIt { matched.append(r.id) } else { notOn.append(r.id) } }
        }
        if undated > 0 {
            unresolved.append(String(localized: "\(undated) movements of the account have no day and cannot be placed in a period", bundle: L10n.bundle, comment: "Statement check, one reason in a list; the argument is a number of movements"))
        }
        if otherCurrency > 0 {
            unresolved.append(String(localized: "\(otherCurrency) movements of the account in this period are in another currency", bundle: L10n.bundle, comment: "Statement check, one reason in a list; the argument is a number of movements"))
        }
        return CaseMoneyStatementCheck(statementID: st.id, accountID: st.accountID, periodStart: st.periodStart, periodEnd: st.periodEnd, currency: st.currency,
                                       opening: opening, expectedClosing: opening == nil ? nil : bal, stated: stated, rows: rows,
                                       matched: matched, notOnStatement: notOn, unresolved: unresolved)
    }

    /// Statements counted once per account, period and currency (a copy of a statement is not a second statement).
    public var distinctStatements: [CaseMoneyStatement] {
        var seen = Set<String>()
        return statements.filter(\.isActive).sorted { ($0.periodStart, $0.recordedAt) < ($1.periodStart, $1.recordedAt) }.filter { seen.insert($0.periodKey).inserted }
    }

    /// Gaps between one account's statements.
    public func missingPeriods() -> [(account: UUID, start: String, end: String)] {
        var out: [(UUID, String, String)] = []
        let cal = Self.utcCalendar
        for (acct, sts) in Dictionary(grouping: distinctStatements, by: \.accountID) {
            let sorted = sts.sorted { $0.periodStart < $1.periodStart }
            var coveredTo: String? = nil
            for s in sorted {
                if let c = coveredTo, let end = Self.date(c), let next = cal.date(byAdding: .day, value: 1, to: end), let start = Self.date(s.periodStart),
                   next < start, let last = cal.date(byAdding: .day, value: -1, to: start) {
                    out.append((acct, Self.day(next), Self.day(last)))
                }
                coveredTo = max(coveredTo ?? s.periodEnd, s.periodEnd)
            }
        }
        return out.sorted { ($0.0.uuidString, $0.1) < ($1.0.uuidString, $1.1) }
    }

    /// Dated movements of an account that no statement of that account covers, by account and month.
    public func uncoveredMovements() -> [(account: UUID, month: String, records: [UUID])] {
        var out: [String: (UUID, String, [UUID])] = [:]
        let sts = distinctStatements
        for r in current where r.kind.isMovement && r.statementID == nil {
            guard let d = r.date else { continue }
            for acct in [r.payerAccountID, r.payeeAccountID].compactMap({ $0 }) where account(acct) != nil {
                let covered = sts.contains { $0.accountID == acct && d >= $0.periodStart && d <= $0.periodEnd }
                guard !covered else { continue }
                let month = String(d.prefix(7))
                out["\(acct)|\(month)", default: (acct, month, [])].2.append(r.id)
            }
        }
        return out.values.map { ($0.0, $0.1, $0.2) }.sorted { ($0.0.uuidString, $0.1) < ($1.0.uuidString, $1.1) }
    }

    // MARK: MONEY-11 proposals (derived; the repository stores each key once)

    public struct ProposedGap: Sendable, Equatable { public let key: String; public let kind: CaseMoneyGapProposal.Kind; public let account: UUID?; public let start: String; public let end: String; public let deliverable: String; public let reason: String }

    public func proposedGaps() -> [ProposedGap] {
        var out: [ProposedGap] = []
        let name = { (id: UUID) in self.account(id)?.title ?? "the account" }
        for g in missingPeriods() {
            out.append(ProposedGap(key: "missing|\(g.account.uuidString.lowercased())|\(g.start)|\(g.end)", kind: .missingStatement, account: g.account, start: g.start, end: g.end,
                                   deliverable: "The statement of \(name(g.account)) for \(g.start) – \(g.end): opening and closing balance and every entry.",
                                   reason: "The case has statements before and after this period but none for it."))
        }
        for u in uncoveredMovements() {
            let (start, end) = Self.monthBounds(u.month)
            out.append(ProposedGap(key: "uncovered|\(u.account.uuidString.lowercased())|\(u.month)", kind: .uncoveredMovements, account: u.account, start: start, end: end,
                                   deliverable: "The statement of \(name(u.account)) covering \(u.month), to check \(u.records.count) recorded movement(s) against it.",  // l10n-exempt: proposal stored in the ledger
                                   reason: "\(u.records.count) movement(s) of this account in \(u.month) are recorded, but no statement covers that month."))  // l10n-exempt: proposal stored in the ledger
        }
        for st in distinctStatements {
            let c = check(st)
            guard c.state == .difference || !c.notOnStatement.isEmpty else { continue }
            out.append(ProposedGap(key: "unreconciled|\(st.periodKey)", kind: .unreconciledStatement, account: st.accountID, start: st.periodStart, end: st.periodEnd,
                                   deliverable: "An explanation, with supporting records, of why \(name(st.accountID)) does not reconcile for \(st.periodStart) – \(st.periodEnd).",
                                   reason: L10n.withLanguage(.en) { c.label }))   // stored in the ledger: the English record
        }
        return out
    }

    static func monthBounds(_ month: String) -> (String, String) {
        let cal = utcCalendar
        guard let start = date(month + "-01"), let next = cal.date(byAdding: .month, value: 1, to: start),
              let last = cal.date(byAdding: .day, value: -1, to: next) else { return (month, month) }
        return (day(start), day(last))
    }

    // MARK: MONEY-08 conversion

    /// One figure in every currency it has, converted to `target` only through recorded rates.
    public func converted(_ pick: (CaseMoneyOutcome) -> Decimal, figure: String, to target: String) -> CaseMoneyConvertedTotal {
        let (byCurrency, _) = outcomes()
        var parts: [CaseMoneyConvertedTotal.Part] = []
        var missing: [String] = []
        for (cur, o) in byCurrency.sorted(by: { $0.key < $1.key }) {
            let v = pick(o)
            guard v != 0 else { continue }
            if cur == target {
                parts.append(.init(currency: cur, original: v, converted: v, conversion: CaseMoneyConversion(id: UUID(), from: cur, to: cur, rate: 1, rateText: "1",
                    rateDate: "—", rateSource: "same currency", method: "no conversion", recordedBy: "", recordedAt: .distantPast, withdrawnAt: nil)))
            } else if let c = conversions.filter({ $0.isActive && $0.from == cur && $0.to == target }).max(by: { $0.recordedAt < $1.recordedAt }) {
                parts.append(.init(currency: cur, original: v, converted: v * c.rate, conversion: c))
            } else {
                missing.append(cur)
            }
        }
        return CaseMoneyConvertedTotal(target: target, figure: figure, parts: parts, notConverted: missing)
    }

    // MARK: MONEY-01 views

    /// The accounts a case person holds or controls (as recorded), and every record moving money in or out of them.
    public func forPerson(_ personID: UUID) -> (accounts: [CaseMoneyAccount], relations: [CaseMoneyOwnership], records: [CaseMoneyRecord]) {
        let rel = ownership.filter { $0.isActive && $0.holderPersonID == personID }
        let ids = Set(rel.map(\.accountID))
        return (accounts.filter { ids.contains($0.id) }, rel,
                current.filter { r in [r.payerAccountID, r.payeeAccountID].contains { $0.map(ids.contains) ?? false } })
    }

    /// Dated records in day order (the time view).
    public var timeline: [CaseMoneyRecord] { current.filter { $0.date != nil }.sorted { ($0.date ?? "", $0.recordedAt) < ($1.date ?? "", $1.recordedAt) } }

    // MARK: MONEY-12 the same figures on every surface

    /// The case's movements as forensic schedule rows (one per TRANSACTION, every occurrence named), so the studio's own
    /// arithmetic gives the same figures.
    public func scheduleRows() -> [FATransaction] {
        transactions().transactions.map { t in
            var row = FATransaction()
            row.date = t.date ?? ""
            row.descriptionText = t.primary.description ?? t.kind.label
            row.payer = account(t.primary.payerAccountID)?.title ?? (t.primary.payerName ?? "")
            row.payee = account(t.primary.payeeAccountID)?.title ?? (t.primary.payeeName ?? "")
            row.amount = t.primary.amountText
            row.currency = t.currency
            row.kind = t.kind.faKind
            row.reference = t.primary.reference
            row.account = account(t.primary.payerAccountID)?.identifier ?? account(t.primary.payeeAccountID)?.identifier ?? ""
            row.sourceDoc = t.records.map(\.provenance).joined(separator: "; ")
            row.confirmedDistinct = true      // identity was settled here; the schedule must not merge them again
            if let v = t.primary.amount { row.amount = FAMoney.format(v.magnitude, currency: t.currency) }
            return row
        }
    }
}

// MARK: - Canonical figures (ARCH-10: the map, the tools list, the report and the AI's money tool read these same lines)

/// One canonical money figure of a case: computed once by CaseMoneyLedger.outcomes(), never re-added by a surface.
public nonisolated struct CaseMoneyFigureLine: Hashable, Sendable {
    public enum Figure: String, Sendable, CaseIterable {
        case grossPaid, received, returned, fees, outstanding, disputed, onward, internalTransfers, net
        public var label: String {
            switch self {
            case .grossPaid: return "Gross paid"
            case .received: return "Received"
            case .returned: return "Returned (refunds, reversals)"
            case .fees: return "Fees"
            case .outstanding: return "Outstanding (invoices and claims not settled)"
            case .disputed: return "Disputed"
            case .onward: return "Onward hops (already in gross, not added)"
            case .internalTransfers: return "Transfers between own accounts (not added)"
            case .net: return CaseMoneyOutcome.netLabel
            }
        }
    }
    public let currency: String
    public let figure: Figure
    /// Exact (Decimal), in the currency's own unit; never converted.
    public let amount: Decimal
    /// How many transactions it counts (nil for the net, which is derived from the others).
    public let transactions: Int?
    public var text: String { text(locale: nil) }
    /// Owner 2026-12-18 — the figure in a case's number conventions (nil: the fixed form, as `text`).
    public func text(locale: Locale?) -> String { "\(FAMoney.label(currency)) \(FAMoney.format(amount, currency: currency, locale: locale))" }
}

public extension CaseMoneyLedger {
    /// Every figure by currency (currencies sorted, figures in a fixed order, the net last) — the one source the map,
    /// the list, the report and the AI tools show.
    nonisolated func figures() -> [CaseMoneyFigureLine] {
        var out: [CaseMoneyFigureLine] = []
        for (cur, o) in outcomes().byCurrency.sorted(by: { $0.key < $1.key }) {
            let pairs: [(CaseMoneyFigureLine.Figure, CaseMoneyFigure)] = [(.grossPaid, o.grossPaid), (.received, o.received), (.returned, o.returned),
                                                                          (.fees, o.fees), (.outstanding, o.outstanding), (.disputed, o.disputed),
                                                                          (.onward, o.onward), (.internalTransfers, o.internalTransfers)]
            for (fig, f) in pairs { out.append(CaseMoneyFigureLine(currency: cur, figure: fig, amount: f.amount, transactions: f.transactions)) }
            out.append(CaseMoneyFigureLine(currency: cur, figure: .net, amount: o.netOutflow, transactions: nil))
        }
        return out
    }

    /// The records one figure line rests on, each with its provenance (case plan 2026-11-16, MONEY-13: every counted entry
    /// opens). The net is arithmetic over other figures and rests on no record of its own.
    nonisolated func records(for line: CaseMoneyFigureLine) -> [CaseMoneyRecord] {
        guard let o = outcomes().byCurrency[line.currency] else { return [] }
        let figure: CaseMoneyFigure?
        switch line.figure {
        case .grossPaid: figure = o.grossPaid
        case .received: figure = o.received
        case .returned: figure = o.returned
        case .fees: figure = o.fees
        case .outstanding: figure = o.outstanding
        case .disputed: figure = o.disputed
        case .onward: figure = o.onward
        case .internalTransfers: figure = o.internalTransfers
        case .net: figure = nil
        }
        return figure.map(drill) ?? []
    }

    /// Look-alike pairs no rule or person has settled: counted once until a person decides they are one payment or two
    /// (MONEY-04's decision; case plan 2026-11-16, MONEY-13).
    nonisolated func undecidedPairs() -> [(a: CaseMoneyRecord, b: CaseMoneyRecord)] {
        transactions().candidates.compactMap { pair in
            guard let a = record(pair.0), let b = record(pair.1) else { return nil }
            return (a, b)
        }
    }
}

// MARK: - Ease fixes A: the money records as the case check reads them

public extension CaseMoneyLedger {
    /// Each real payment once (records of one payment, statement copies included, are one movement), with its payee as
    /// recorded — names, the payee account's identifier and label, and the account's recorded holders — and where each of
    /// its records comes from. Only readable amounts with a stated currency; nothing is converted.
    nonisolated func contradictionMovements() -> [CaseContradictionFinder.MoneyMovement] {
        transactions().transactions.compactMap { t in
            guard !t.currency.isEmpty, t.currency != FAMoney.ambiguousDollar, t.primary.amount != nil else { return nil }
            var payee: [String] = []
            for r in t.records {
                if let n = r.payeeName, !payee.contains(n) { payee.append(n) }
                guard let a = account(r.payeeAccountID) else { continue }
                // Names first (the first is the one shown), then the account's label and number.
                for o in ownership where o.isActive && o.accountID == a.id && o.relation.definesParty && !payee.contains(o.holderName) {
                    payee.append(o.holderName)
                }
                for n in [a.label, a.identifier].compactMap({ $0 }) where !payee.contains(n) { payee.append(n) }
            }
            let sources = t.records.map { r in
                CaseContradictionFinder.MoneyMovement.Source(sourceVersionID: r.sourceVersionID, dateText: r.dateText ?? r.date, amountText: r.amountText,
                                                             reference: r.reference, quote: r.quote)
            }
            return CaseContradictionFinder.MoneyMovement(kind: t.kind.rawValue, amount: t.amount, currency: t.currency, day: t.date, payee: payee,
                                                         sources: sources, uncertain: t.uncertain > 0)
        }
    }
}

// MARK: - Report text (the report and the exported package use this one text)

public nonisolated enum CaseMoneyReport {
    /// The AI money tool's result: the canonical lines, one per figure, exact amounts in their own currency.
    public static func toolText(_ figures: [CaseMoneyFigureLine]) -> String {
        guard !figures.isEmpty else { return "Money of this case: no classified money movement is recorded." }
        var lines = ["Money figures of this case (computed by the app's money service from the recorded money records; arithmetic, not a finding):"]
        for f in figures {
            lines.append("- \(f.currency) · \(f.figure.label): \(f.text)" + (f.transactions.map { " (\($0) transaction\($0 == 1 ? "" : "s"))" } ?? ""))  // l10n-exempt: AI tool result text
        }
        return lines.joined(separator: "\n")
    }

    public static func markdown(_ l: CaseMoneyLedger) -> String {
        // The report's own language (CaseReportText: the export language while issued, English otherwise): the warnings,
        // labels and statement lines it shares with the screen are read in it too. Amounts, references and names as recorded.
        L10n.withLanguage(CaseReportText.language) { Self.reportMarkdown(l) }
    }

    private static func reportMarkdown(_ l: CaseMoneyLedger) -> String {
        // Owner 2026-12-18 — amounts in the case country's grouping and decimal mark (in the report's language); a case
        // with no country keeps the fixed form. Each amount keeps its own currency code.
        let loc = CaseConventions.exportLocale(caseID: l.caseID, language: CaseReportText.language)
        var out = "## " + CaseReportText.text("report.money.heading", "Money") + "\n\n"
        let (byCurrency, warnings) = l.outcomes()
        let (txs, candidates) = l.transactions()
        let figures = l.figures()
        if byCurrency.isEmpty { out += "_" + CaseReportText.text("report.money.none", "No classified money movement is recorded in this case.") + "_\n" }
        for (cur, o) in byCurrency.sorted(by: { $0.key < $1.key }) {
            let m = { (d: Decimal) in "\(FAMoney.label(cur)) \(FAMoney.format(d, currency: cur, locale: loc))" }
            out += "### \(FAMoney.label(cur))\n\n"
            let cols = [CaseReportText.text("report.money.figure", "Figure"), CaseReportText.text("report.money.amount", "Amount"), CaseReportText.text("report.money.records", "Records")]
            out += "| " + cols.joined(separator: " | ") + " |\n|---|---|---|\n"
            for f in figures where f.currency == cur && f.figure != .net {
                out += "| \(f.figure.label) | \(f.text(locale: loc)) | \(f.transactions ?? 0) |\n"
            }
            if let net = figures.first(where: { $0.currency == cur && $0.figure == .net }) { out += "\n**\(net.figure.label)** \(net.text(locale: loc))\n" }
            if o.ifCandidatesSeparate != 0 {
                out += "\n_" + CaseReportText.format("report.money.lookAlike", "If the unresolved look-alike records are separate payments, the figures above are low by %@ in total.", m(o.ifCandidatesSeparate)) + "_\n"
            }
            out += "\n"
        }
        if byCurrency.count > 1 { out += "_" + CaseReportText.text("report.money.perCurrency", "Each currency is totalled on its own; nothing is converted unless a conversion with its rate is shown below.") + "_\n\n" }
        for c in l.conversions where c.isActive { out += "- " + CaseReportText.format("report.money.rate", "Recorded rate: %@", c.line) + "\n" }
        // Investigator's run 2026-12-16: what Auto-fill added outside bank statements and no person has accepted is listed
        // here, out of every figure above, whatever the figures hold (also when nothing counts yet).
        let waiting = l.awaitingReviewRecords
        if !waiting.isEmpty {
            out += "\n_" + CaseReportText.format("report.money.awaitingReview",
                "Auto-filled, awaiting your review — not in the figures above until you accept them: %@.", String(waiting.count)) + "_\n"
            for r in waiting { out += "- \(r.display(locale: loc)) — \(r.kind.label) — \(r.provenance)\n" }
        }
        out += "\n### " + CaseReportText.text("report.money.transactions", "Transactions") + "\n\n"
        let txCols = [CaseReportText.text("report.money.day", "Day"), CaseReportText.text("report.money.kind", "Kind"), CaseReportText.text("report.money.amount", "Amount"),
                      CaseReportText.text("report.money.reference", "Reference"), CaseReportText.text("report.money.identity", "Identity"), CaseReportText.text("report.money.records", "Records")]
        out += "| " + txCols.joined(separator: " | ") + " |\n|---|---|---|---|---|---|\n"
        for t in txs {
            out += "| \(t.date ?? "—") | \(t.kind.label) | \(t.primary.display(locale: loc)) | \(t.primary.reference ?? "—") | \(t.basis.label) | \(t.records.map(\.provenance).joined(separator: "; ")) |\n"
        }
        if !candidates.isEmpty {
            out += "\n_" + CaseReportText.format("report.money.pairs", "Pairs of records that may be one payment or two: %@ — they are counted once until a person confirms or splits them.", String(candidates.count)) + "_\n"
        }
        if !l.unclassified.isEmpty { out += "\n_" + CaseReportText.format("report.money.unclassified", "Not in any figure — amounts not yet classified: %@.", String(l.unclassified.count)) + "_\n" }
        if !l.mentions.isEmpty {
            out += "_" + CaseReportText.format("report.money.mentions", "Not movements (invoices, claims, balances, allegations, estimates, assets): %@ — listed, never added to paid or lost.", String(l.mentions.count)) + "_\n"
        }
        if !l.amended.isEmpty { out += "_" + CaseReportText.format("report.money.amended", "Replaced by an amendment (kept, not counted): %@.", String(l.amended.count)) + "_\n" }
        for w in warnings { out += "\n- \(w)" }
        for st in l.distinctStatements {
            let head = CaseReportText.format("report.money.statement", "Statement %1$@ %2$@ – %3$@:", l.account(st.accountID)?.title ?? "", st.periodStart, st.periodEnd)
            out += "\n\n**\(head)** \(l.check(st).label)"
        }
        for g in l.missingPeriods() {
            let account = l.account(g.account)?.title ?? CaseReportText.text("report.money.account", "account")
            out += "\n\n**" + CaseReportText.text("report.money.noStatement", "No statement:") + "** \(account) \(g.start) – \(g.end)."
        }
        return out + "\n"
    }
}

// MARK: - Statement rows (MONEY-07 import)

/// One row of a statement table, as written.
public nonisolated struct CaseMoneyStatementRow: Sendable, Equatable {
    public let row: Int
    public let date: String?
    public let dateText: String
    public let description: String
    public let reference: String?
    public let debit: String?
    public let credit: String?
}

/// Reads the rows of a statement written as a table (Markdown pipes, or comma/tab separated) whose header names a date and a
/// debit/credit (or withdrawal/deposit) column. Only ISO days (yyyy-MM-dd) become days; any other date stays as written.
public nonisolated enum CaseMoneyStatementParser {
    /// Persona walk 2026-12-07 (the forensic accountant) — the account number a statement states in its own words
    /// ("Account number: 0012 3456 78", "A/c No. XXXX8804", "Acct #: 552-019"), or nil. Auto-fill imports a statement only
    /// under the account it names; it never assigns one.
    public static func statedAccount(_ text: String) -> String? {
        let pattern = #"(?i)\b(?:account\s*(?:number|no\.?|#)|a/c\s*(?:no\.?|#)?|acct\.?\s*(?:no\.?|#)?)\s*[:#.]?\s*([0-9Xx*][0-9Xx*\- ]{2,30}[0-9])"#
        guard let r = text.range(of: pattern, options: .regularExpression) else { return nil }
        let id = text[r].replacingOccurrences(of: #"(?i)^(?:account\s*(?:number|no\.?|#)|a/c\s*(?:no\.?|#)?|acct\.?\s*(?:no\.?|#)?)\s*[:#.]?\s*"#,
                                              with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        return id.isEmpty ? nil : id
    }

    /// The currency a statement states: "Currency: INR", else the only common currency code written in it. Nil when it
    /// states none, or more than one.
    public static func statedCurrency(_ text: String) -> String? {
        let common: Set<String> = ["USD", "EUR", "GBP", "INR", "JPY", "CNY", "AUD", "CAD", "CHF", "SGD", "HKD", "AED", "NZD", "ZAR",
                                   "SEK", "NOK", "DKK", "SAR", "MYR", "THB", "PHP", "IDR", "KRW", "BRL", "MXN", "PKR", "BDT", "LKR", "NPR"]
        if let r = text.range(of: #"(?i)\bcurrency\s*[:\-]?\s*[A-Za-z]{3}\b"#, options: .regularExpression) {
            let code = String(text[r].suffix(3)).uppercased()
            if common.contains(code) || Locale.commonISOCurrencyCodes.contains(code) { return code }
        }
        let found = Set(text.split(whereSeparator: { !$0.isLetter }).map(String.init).filter { common.contains($0) })
        return found.count == 1 ? found.first : nil
    }

    /// The text's lines, split on CRLF, CR or LF (deep dive batch 3: a CRLF is ONE Swift Character, so splitting on "\n"
    /// found a single line in a Windows file — 0 rows, reported as success).
    static func lines(_ text: String) -> [String] {
        var out: [String] = []
        var line = String.UnicodeScalarView()
        var previousCR = false
        for scalar in text.unicodeScalars {
            if scalar == "\n", previousCR { previousCR = false; continue }
            previousCR = scalar == "\r"
            if scalar == "\r" || scalar == "\n" { out.append(String(line)); line = String.UnicodeScalarView(); continue }
            line.append(scalar)
        }
        out.append(String(line))
        return out
    }

    /// The cells of one line: a Markdown pipe row, tab separated, or comma separated read as RFC 4180 (a quoted field may
    /// hold a comma or a quote — deep dive batch 3; it was split naively). nil for a line with no columns.
    static func cells(_ line: String) -> [String]? {
        if line.hasPrefix("|") {
            return line.split(separator: "|", omittingEmptySubsequences: false).dropFirst().dropLast().map { $0.trimmingCharacters(in: .whitespaces) }
        }
        if line.contains("\t") { return line.components(separatedBy: "\t").map { $0.trimmingCharacters(in: .whitespaces) } }
        if line.contains(",") { return (CSVRowReader.rows(line).first ?? []).map { $0.trimmingCharacters(in: .whitespaces) } }
        return nil
    }

    /// An amount cell that holds no amount: blank, a dash, or zero ("0.00", "INR 0") — the unused side of a debit/credit pair.
    static func amountCell(_ v: String?) -> String? {
        guard let t = v?.trimmingCharacters(in: .whitespaces), !t.isEmpty else { return nil }
        if t.allSatisfy({ "-–—".contains($0) }) { return nil }
        if let value = FAMoney.read(t)?.value, value == 0 { return nil }
        return t
    }

    /// An opening, closing, balance-forward or total line of a statement (not an entry).
    public static func isBalanceOrTotal(_ r: CaseMoneyStatementRow) -> Bool {
        let pattern = #"(?i)\b(opening|closing)\s+balance\b|^\s*(sub-?\s?)?totals?\b|\bbalance\s+(b/f|c/f|brought\s+forward|carried\s+forward)\b|\b(brought|carried)\s+forward\b"#
        return [r.description, r.dateText].contains { $0.range(of: pattern, options: .regularExpression) != nil }
    }

    static func isHeader(_ lower: [String]) -> Bool {
        lower.contains(where: { $0.contains("date") }) && lower.contains(where: { ["debit", "credit", "withdrawal", "deposit", "withdrawals", "deposits"].contains($0) })
    }

    /// A11 (owner 2026-12-06) — one column of a line whose columns are set apart by runs of spaces (text read from a PDF or a
    /// scan): its text and where it starts and ends on the line.
    struct SpacedCell { let text: String; let start: Int; let end: Int }

    /// The space-set columns of a line: two or more spaces part them; a single space stays inside a cell.
    static func spacedCells(_ raw: String) -> [SpacedCell] {
        var out: [SpacedCell] = []
        let chars = Array(raw.replacingOccurrences(of: "\t", with: "    "))
        var i = 0
        while i < chars.count {
            while i < chars.count, chars[i] == " " { i += 1 }
            guard i < chars.count else { break }
            let start = i
            var end = i
            while i < chars.count {
                if chars[i] == " " {
                    var j = i; while j < chars.count, chars[j] == " " { j += 1 }
                    if j - i >= 2 || j == chars.count { break }
                    i = j; continue
                }
                i += 1; end = i
            }
            out.append(SpacedCell(text: String(chars[start..<end]), start: start, end: end))
        }
        return out
    }

    /// A line's cells placed under the header's columns by position, as a reader reads a printed statement: a cell that
    /// starts under a heading (left-aligned) or ends under it (right-aligned) belongs to it; otherwise the nearest heading.
    /// A column with nothing under it is empty (the unused debit or credit). nil when two cells fall under one heading.
    static func aligned(_ cells: [SpacedCell], under header: [SpacedCell]) -> [String]? {
        var out = [String](repeating: "", count: header.count)
        var used = Set<Int>()
        for c in cells {
            let left = header.firstIndex { c.start >= $0.start - 2 && c.start <= $0.end }
            let right = header.firstIndex { c.end >= $0.start && c.end <= $0.end + 2 }
            let centre = Double(c.start + c.end) / 2
            let nearest = header.indices.min { abs(Double(header[$0].start + header[$0].end) / 2 - centre) < abs(Double(header[$1].start + header[$1].end) / 2 - centre) }
            guard let col = left ?? right ?? nearest, !used.contains(col) else { return nil }
            used.insert(col); out[col] = c.text
        }
        return out
    }

    /// A space-set line that is a statement entry: it starts with a day ("2026-03-04", "04/03/2026", "4 Mar 2026").
    static func startsWithDay(_ s: String) -> Bool {
        s.range(of: #"^\d{1,4}[-/.]\d{1,2}[-/.]\d{1,4}|^\d{1,2}[ -][A-Za-z]{3,9}[ -]\d{2,4}"#, options: .regularExpression) != nil
    }

    /// The statement's table: its header (lower-cased) and each data line's cells (nil: a line that does not fit the
    /// header's columns). Delimited text (pipes, tabs, commas) as before; when no delimited header is found, text whose
    /// columns are set apart by spaces, where only lines that start with a day are entries (a page's title, footer or
    /// running heading is not).
    static func table(_ text: String) -> (header: [String]?, rows: [(line: Int, cells: [String]?)]) {
        let all = lines(text)
        var header: [String]? = nil
        var rows: [(line: Int, cells: [String]?)] = []
        for (i, raw) in all.enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, let cells = cells(line) else { continue }   // a line with no columns (a title or a footer) is not a row
            let lower = cells.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            if header == nil { if isHeader(lower) { header = lower }; continue }
            if cells.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).allSatisfy { "-: ".contains($0) } }) { continue }
            rows.append((i + 1, cells))
        }
        if header != nil { return (header, rows) }
        var spacedHeader: [SpacedCell]? = nil
        rows = []
        for (i, raw) in all.enumerated() {
            let cells = spacedCells(raw)
            guard cells.count >= 3 else { continue }
            if spacedHeader == nil {
                if isHeader(cells.map { $0.text.lowercased() }) { spacedHeader = cells }
                continue
            }
            guard let h = spacedHeader, startsWithDay(cells[0].text) else { continue }
            rows.append((i + 1, aligned(cells, under: h)))
        }
        return (spacedHeader?.map { $0.text.lowercased() }, rows)
    }

    /// Persona walk 2026-12-07 (forensic accountant): a statement's own date style ("03/04/2026", "3 Apr 2026", "04-03-26")
    /// read as a day — day-first or month-first decided from the statement's other dates (a "13/04" settles it). A date
    /// that stays ambiguous (every date could be either way) is kept as written and is not guessed.
    static func isoDay(_ text: String, dayFirst: Bool?) -> String? {
        if text.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil { return text }
        guard let found = VerifiedAnswerComposer.values(in: text).dates.first(where: { $0.day != nil && $0.year != nil }) else { return nil }
        if found.swappable, dayFirst == nil, found.day != found.month { return nil }
        let d = DateOrder.resolved(found, dayFirst: dayFirst)
        guard var year = d.year, let day = d.day, (1...12).contains(d.month), (1...31).contains(day) else { return nil }
        if year < 100 { year += 2000 }
        return String(format: "%04d-%02d-%02d", year, d.month, day)
    }

    public static func rows(_ text: String) -> [CaseMoneyStatementRow] {
        let t = table(text)
        var out: [CaseMoneyStatementRow] = []
        var n = 0
        let dateColumn = t.header?.firstIndex { $0.contains("date") }
        let order = DateOrder.dayFirst(t.rows.compactMap { r in dateColumn.flatMap { i in r.cells.flatMap { i < $0.count ? $0[i] : nil } } }.joined(separator: "\n"))
        for (_, row) in t.rows {
            guard let h = t.header, let cells = row, cells.count == h.count else { continue }
            func col(_ names: [String]) -> String? {
                guard let i = h.firstIndex(where: { c in names.contains { c.contains($0) } }) else { return nil }
                let v = cells[i]; return v.isEmpty ? nil : v
            }
            let dateText = col(["date"]) ?? ""
            n += 1
            let iso = Self.isoDay(dateText, dayFirst: order)
            out.append(CaseMoneyStatementRow(row: n, date: iso, dateText: dateText, description: col(["description", "narration", "particulars", "details"]) ?? "",
                                             reference: col(["reference", "ref", "utr", "cheque"]), debit: amountCell(col(["debit", "withdrawal"])),
                                             credit: amountCell(col(["credit", "deposit"]))))
        }
        return out
    }

    /// S12 (ADAPT-08) — why a statement text cannot be imported whole: no header naming a date and a debit/credit column,
    /// or data lines (by line number) whose number of columns differs from the header. Empty: every line is accounted for.
    public static func problems(_ text: String) -> [String] {
        let t = table(text)
        let header = t.header
        let bad = t.rows.filter { $0.cells?.count != header?.count }.map(\.line)
        if header == nil { return [String(localized: "no header row names a date column and a debit or credit column.", bundle: L10n.bundle, comment: "Statement import problem; follows: The statement was not imported:")] }
        guard !bad.isEmpty else { return [] }
        let lines = bad.map(String.init).joined(separator: ", ")
        let columns = header?.count ?? 0
        if bad.count == 1 {
            return [String(localized: "line \(lines) does not have the header's \(columns) columns.", bundle: L10n.bundle, comment: "Statement import problem; arguments: the line number, the header's number of columns")]
        }
        return [String(localized: "lines \(lines) do not have the header's \(columns) columns.", bundle: L10n.bundle, comment: "Statement import problem; arguments: the line numbers, the header's number of columns")]
    }

    /// Ease fixes A — every row the import refuses, with why, in the order the import checks them (a row with no amount,
    /// a day that is not a calendar day, both a debit and a credit, a balance or total line, no date). The import refuses
    /// the whole statement on the first; the preview lists them all. Shared, so the two can never disagree.
    public static func refusals(_ parsed: [CaseMoneyStatementRow]) -> [(row: Int, error: CaseMoneyError)] {
        var out: [(row: Int, error: CaseMoneyError)] = []
        for r in parsed where r.debit == nil && r.credit == nil { out.append((r.row, .rowHasNoAmount(r.row))) }
        // S14 part 3 (SEC-10 fuzzing found it) — a day shaped like yyyy-MM-dd that is not a calendar day (2026-02-30).
        for r in parsed where r.date.map({ CaseMoneyLedger.date($0) == nil }) ?? false {
            let row = r.row, dateText = r.dateText
            out.append((r.row, .statementUnreadable(String(localized: "row \(row): “\(dateText)” is not a calendar day", bundle: L10n.bundle, comment: "Statement import refusal; arguments: row number, the date as written"))))
        }
        for r in parsed where !(r.debit == nil && r.credit == nil) && (r.debit ?? r.credit ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            out.append((r.row, .rowHasNoAmount(r.row)))
        }
        // Deep dive batch 3 — both a debit and a credit is not guessed at; a balance or total row is not an entry; a row with
        // no date at all is refused (a date written another way is kept as written).
        for r in parsed where r.debit != nil && r.credit != nil {
            let row = r.row
            out.append((r.row, .statementUnreadable(String(localized: "row \(row) has both a debit and a credit; which one it is was not guessed.", bundle: L10n.bundle, comment: "Statement import refusal; the argument is the row number"))))
        }
        for r in parsed where isBalanceOrTotal(r) {
            let row = r.row
            out.append((r.row, .statementUnreadable(String(localized: "row \(row) is an opening, closing, balance or total line, not an entry — record balances on the statement and remove that line.", bundle: L10n.bundle, comment: "Statement import refusal; the argument is the row number"))))
        }
        for r in parsed where r.dateText.trimmingCharacters(in: .whitespaces).isEmpty {
            let row = r.row
            out.append((r.row, .statementUnreadable(String(localized: "row \(row) has no date.", bundle: L10n.bundle, comment: "Statement import refusal; the argument is the row number"))))
        }
        return out
    }

    /// The kind the import gives a row, and why: a debit is a payment (a fee when the description says fee or charge); a
    /// credit is a receipt (a refund or reversal when the description says so).
    public static func proposedKind(_ row: CaseMoneyStatementRow) -> (kind: CaseMoneyKind, basis: String) {
        let d = row.description.lowercased()
        let isDebit = row.debit != nil
        var kind: CaseMoneyKind = isDebit ? .payment : .receipt
        var basis = isDebit ? "debit column" : "credit column"
        // AI split AI-48 (owner 2026-11-23): what the description's words mean (fee, refund, reversal) is the AI's to judge —
        // the column alone is exact. The words stay a hint in the basis; the AI's money records classify (CaseAIUnderstanding).
        if !RetiredPaths.isOn(.ruleUnderstanding) {
            if d.range(of: #"\b(fee|charges?|commission|refund|revers)"#, options: .regularExpression) != nil {
                basis += "; hint: the description mentions a fee, refund or reversal — the AI or you classify it"
            }
            return (kind, basis)
        }
        if d.range(of: #"\b(fee|charges?|commission)\b"#, options: .regularExpression) != nil, isDebit { kind = .fee; basis += "; the description says fee/charge" }
        if !isDebit, d.range(of: #"\brefund"#, options: .regularExpression) != nil { kind = .refund; basis += "; the description says refund" }
        if !isDebit, d.range(of: #"\brevers"#, options: .regularExpression) != nil { kind = .reversal; basis += "; the description says reversal" }
        return (kind, basis)
    }

    /// Ease fixes A — what an import of `text` would do, before anything is written: each row with its day, amount (read
    /// exactly, or "not read"), proposed kind and, for a refused row, why. `currency` reads the amounts; `period` (when
    /// chosen) refuses rows dated outside it.
    public static func preview(_ text: String, currency: String?, period: (start: String, end: String)? = nil) -> CaseMoneyStatementPreview {
        let fileProblems = problems(text)
        let parsed = fileProblems.isEmpty ? rows(text) : []
        var reasons: [Int: [String]] = [:]
        for r in refusals(parsed) { reasons[r.row, default: []].append(CaseMoneyStatementPreview.reason(r.error)) }
        if let period {
            for r in parsed {
                guard let d = r.date, CaseMoneyLedger.date(d) != nil, d < period.start || d > period.end else { continue }
                let row = r.row, start = period.start, end = period.end
                reasons[r.row, default: []].append(String(localized: "Row \(row) is dated \(d), outside the statement period \(start) – \(end).", bundle: L10n.bundle, comment: "Statement import refusal; arguments: row number, its day, the period's first and last day"))
            }
        }
        let cur = currency.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0.uppercased() }
        var out: [CaseMoneyStatementPreview.Row] = []
        for r in parsed {
            let amount = r.debit ?? r.credit
            let proposed = proposedKind(r)
            var reading = "—"
            if let amount {
                let read = CaseFileRepository.readMoney(amount, currency: cur)
                if let v = read.value {
                    reading = "\(FAMoney.label(read.currency)) \(FAMoney.format(v.magnitude, currency: read.currency))"
                } else {
                    reading = String(localized: "not read — kept as written (“\(amount)”); it enters no figure until it is amended", bundle: L10n.bundle, comment: "Statement import preview; the argument is the amount as written")
                }
            }
            let refused = reasons[r.row].map { $0.joined(separator: " ") }
            var side = "—"
            if r.debit != nil {
                side = String(localized: "Debit", bundle: L10n.bundle, comment: "Statement row side")
            } else if r.credit != nil {
                side = String(localized: "Credit", bundle: L10n.bundle, comment: "Statement row side")
            }
            out.append(.init(row: r.row, dateText: r.dateText, description: r.description, reference: r.reference, amountText: amount,
                             side: side, reading: reading, kind: refused == nil ? proposed.kind : nil, kindBasis: proposed.basis, refusal: refused))
        }
        let days = parsed.compactMap(\.date).filter { CaseMoneyLedger.date($0) != nil }.sorted()
        return CaseMoneyStatementPreview(rows: out, fileProblems: fileProblems, firstDay: days.first, lastDay: days.last)
    }
}

/// Ease fixes A — a statement import as it would be, before it is confirmed (nothing written).
public nonisolated struct CaseMoneyStatementPreview: Sendable, Equatable {
    public struct Row: Sendable, Equatable, Identifiable {
        public var id: Int { row }
        public let row: Int
        public let dateText: String
        public let description: String
        public let reference: String?
        public let amountText: String?
        /// "Debit", "Credit" or "—".
        public let side: String
        /// The amount as read ("INR 50,000.00"), or why it is not read.
        public let reading: String
        /// The kind the import proposes (nil: the row is refused).
        public let kind: CaseMoneyKind?
        public let kindBasis: String
        /// Why the row is refused (nil: it can be imported).
        public let refusal: String?
    }
    public let rows: [Row]
    /// Why the file as a whole cannot be read (no header, lines with the wrong number of columns).
    public let fileProblems: [String]
    /// The first and last day the rows give (to propose the statement period).
    public let firstDay: String?
    public let lastDay: String?
    public var refused: [Row] { rows.filter { $0.refusal != nil } }
    public var importable: [Row] { rows.filter { $0.refusal == nil } }
    /// All or nothing: the statement is imported only when every row can be.
    public var canImport: Bool { fileProblems.isEmpty && refused.isEmpty && !rows.isEmpty }

    /// A refusal in plain words, without the "nothing was added" wrapper.
    static func reason(_ e: CaseMoneyError) -> String {
        switch e {
        case .statementUnreadable(let why): return why.prefix(1).uppercased() + why.dropFirst()
        default: return e.errorDescription ?? String(describing: e)
        }
    }
}

/// Ease fixes A — what one statement import did (or, refused, why nothing was written).
public nonisolated struct CaseMoneyStatementImportReceipt: Sendable, Equatable {
    public struct Refused: Sendable, Equatable { public let row: Int; public let reason: String }
    public let written: Bool
    public let statementID: UUID?
    public let accountID: UUID?
    public let imported: [UUID]
    public let refused: [Refused]
    /// Reasons the whole file was refused (no header, wrong columns, no rows).
    public let fileProblems: [String]
    /// Rows whose amount could not be read without guessing (imported, kept as written, in no figure).
    public let notRead: Int
    /// Where the statement is recorded as coming from: a document of the case, or the file as supplied.
    public let source: String
    public var summary: String {
        guard written else {
            var why = fileProblems
            why += refused.map(\.reason)
            let count = refused.count
            let head = String(localized: "Nothing was imported: \(count) rows refused.", bundle: L10n.bundle, comment: "Statement import result; the argument is a number of rows")
            return ([head] + why).joined(separator: " ")
        }
        let count = imported.count
        var parts = [String(localized: "\(count) rows imported, 0 refused, from \(source).", bundle: L10n.bundle, comment: "Statement import result; arguments: number of rows, where the statement comes from")]
        if notRead > 0 {
            parts.append(String(localized: "\(notRead) amounts could not be read without guessing: they are kept as written and enter no figure.", bundle: L10n.bundle, comment: "Statement import result; the argument is a number of amounts"))
        }
        return parts.joined(separator: " ")
    }
}

/// Ease fixes A — a document of the case a money record or statement can be tied to.
public nonisolated struct CaseMoneyDocument: Sendable, Hashable, Identifiable {
    public let id: UUID
    public let name: String
    public let contentHash: String
}

/// Ease fixes A — what a statement import records: the account (chosen, or new), the period, the currency and the rows.
public nonisolated struct CaseMoneyStatementImport: Sendable {
    public var accountID: UUID?
    /// A new account, when none is chosen.
    public var newAccountIdentifier: String?
    public var newAccountInstitution: String?
    public var periodStart: String
    public var periodEnd: String
    public var currency: String
    public var opening: String?
    public var closing: String?
    public var text: String
    public var fileName: String
    /// SHA-256 of the file's bytes (lower-case hex), recorded for a supplied file.
    public var fileSHA256: String?
    /// The case document the statement is (nil: the file as supplied).
    public var sourceVersionID: UUID?
    /// Kinds the person chose in the preview, by row number (otherwise the proposed kind).
    public var kindOverrides: [Int: CaseMoneyKind] = [:]
    public init(accountID: UUID?, periodStart: String, periodEnd: String, currency: String, text: String, fileName: String) {
        self.accountID = accountID; self.periodStart = periodStart; self.periodEnd = periodEnd; self.currency = currency
        self.text = text; self.fileName = fileName
    }
}

// MARK: - Errors

public nonisolated enum CaseMoneyError: Error, Equatable, LocalizedError {
    case notFound(String)
    case duplicateAccount(UUID)
    case badPeriod
    case alreadyClassified
    /// Ease fixes A — the record already has that kind.
    case sameKind
    case notUnclassified
    case notAMovement
    case sameRecord
    case badRate
    case alreadyDecided
    case alreadyDisputed
    case rowHasNoAmount(Int)
    /// S12 (ADAPT-08) — the statement text has no usable header, or lines whose columns do not match it.
    case statementUnreadable(String)
    public var errorDescription: String? {
        switch self {
        case .notFound(let what): return "The \(what) was not found in this case."
        case .duplicateAccount: return "That account is already recorded in this case."
        case .badPeriod: return "The period ends before it starts."
        case .alreadyClassified: return "This amount is already classified. Record an amendment to change what it is (the original stays)."
        case .notUnclassified: return "Choose a kind for the amount."
        case .sameKind: return "The record already has that kind."
        case .notAMovement: return "Only movements of money can be the same payment or settle an invoice."
        case .sameRecord: return "Choose two different records."
        case .badRate: return "A rate must be one exact positive figure."
        case .alreadyDecided: return "That proposal was already decided."
        case .alreadyDisputed: return "That record is already marked disputed."
        case .rowHasNoAmount(let n): return "Row \(n) has neither a debit nor a credit."
        case .statementUnreadable(let why): return "The statement was not imported: \(why) Nothing was added."
        }
    }
}

/// What a new money record says.
public nonisolated struct CaseMoneyRecordInput: Sendable {
    public var kind: CaseMoneyKind = .unclassified
    public var amountText: String
    public var currency: String? = nil
    public var date: String? = nil
    public var dateText: String? = nil
    public var reference: String? = nil
    public var payerAccountID: UUID? = nil
    public var payeeAccountID: UUID? = nil
    public var payerName: String? = nil
    public var payeeName: String? = nil
    public var description: String? = nil
    public var settlesRecordID: UUID? = nil
    public var sourceVersionID: UUID? = nil
    public var blockID: UUID? = nil
    public var quote: String? = nil
    public var sourceName: String? = nil
    public init(kind: CaseMoneyKind = .unclassified, amountText: String) { self.kind = kind; self.amountText = amountText }
}

// MARK: - Repository

extension CaseFileRepository {

    static func moneyRowInCase(_ db: isolated Database, table: String, _ id: UUID?, caseID: UUID, what: String) throws {
        guard let id else { return }
        guard try !db.query("SELECT 1 FROM \(table) WHERE case_id = ? AND id = ? AND withdrawn_at IS NULL;", [.uuid(caseID), .uuid(id)]).isEmpty else {
            throw CaseMoneyError.notFound(what)
        }
    }

    // MARK: MONEY-01 accounts and statements

    @discardableResult
    public func addMoneyAccount(caseID: UUID, identifier: String, institution: String? = nil, label: String? = nil, currency: String? = nil,
                                sourceVersionID: UUID? = nil, quote: String? = nil, actor: String, at date: Date = Date()) async throws -> UUID {
        let who = try Self.clean(actor, "Actor"), ident = try Self.clean(identifier, "The account identifier")
        let inst = Self.blankToNil(institution)
        let key = CaseMoneyAccount.key(ident, institution: inst)
        guard !key.isEmpty else { throw CaseFileError.blank("The account identifier") }
        let id = UUID()
        try await write("cf_macct", caseID: caseID, actor: who, action: "moneyAccountRecorded", detail: ident, at: date) { db in
            if let s = sourceVersionID, !(try Self.versionInCase(db, s, caseID: caseID)) { throw CaseWorkError.sourceNotInCase }
            if let existing = try db.query("SELECT id FROM case_money_accounts WHERE case_id = ? AND identifier_key = ? AND withdrawn_at IS NULL;",
                                           [.uuid(caseID), .text(key)]).first?.uuid(0) { throw CaseMoneyError.duplicateAccount(existing) }
            try db.exec("""
                INSERT INTO case_money_accounts (id, case_id, identifier, identifier_key, institution, label, currency, source_version_id, quote, recorded_by, recorded_at)
                VALUES (?,?,?,?,?,?,?,?,?,?,?);
                """, [.uuid(id), .uuid(caseID), .text(ident), .text(key), .optionalText(inst), .optionalText(Self.blankToNil(label)),
                      .optionalText(Self.blankToNil(currency)?.uppercased()), sourceVersionID.map { .uuid($0) } ?? .null, .optionalText(Self.blankToNil(quote)),
                      .text(who), .date(date)])
        }
        return id
    }

    @discardableResult
    public func recordAccountRelation(caseID: UUID, accountID: UUID, holderPersonID: UUID? = nil, holderName: String, relation: CaseMoneyRelation,
                                      share: String? = nil, via: String? = nil, validFrom: Date? = nil, validTo: Date? = nil, validText: String? = nil,
                                      basis: CaseMoneyBasis, sourceVersionID: UUID? = nil, quote: String? = nil, suppliedBy: String? = nil,
                                      actor: String, at date: Date = Date()) async throws -> UUID {
        let who = try Self.clean(actor, "Actor"), name = try Self.clean(holderName, "The holder's name")
        if basis == .source, sourceVersionID == nil { throw CaseWorkError.sourceNotInCase }
        if basis == .supplied, Self.blankToNil(suppliedBy) == nil { throw CaseFileError.blank("Who supplied it") }
        if let a = validFrom, let b = validTo, b < a { throw CaseMoneyError.badPeriod }
        let id = UUID()
        try await write("cf_mown", caseID: caseID, actor: who, action: "accountRelationRecorded", detail: "\(relation.rawValue): \(name)", at: date) { db in
            try Self.moneyRowInCase(db, table: "case_money_accounts", accountID, caseID: caseID, what: "account")
            if let p = holderPersonID { try Self.requirePerson(db, p, caseID: caseID) }
            if let s = sourceVersionID, !(try Self.versionInCase(db, s, caseID: caseID)) { throw CaseWorkError.sourceNotInCase }
            try db.exec("""
                INSERT INTO case_money_ownership (id, case_id, account_id, holder_person_id, holder_name, relation, share_text, via_text, valid_from, valid_to,
                    valid_text, basis, source_version_id, quote, supplied_by, recorded_by, recorded_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?);
                """, [.uuid(id), .uuid(caseID), .uuid(accountID), .optionalText(holderPersonID?.uuidString.lowercased()), .text(name), .text(relation.rawValue),
                      .optionalText(Self.blankToNil(share)), .optionalText(Self.blankToNil(via)), .optionalDate(validFrom), .optionalDate(validTo),
                      .optionalText(Self.blankToNil(validText)), .text(basis.rawValue), sourceVersionID.map { .uuid($0) } ?? .null,
                      .optionalText(Self.blankToNil(quote)), .optionalText(Self.blankToNil(suppliedBy)), .text(who), .date(date)])
        }
        return id
    }

    public func withdrawAccountRelation(caseID: UUID, id: UUID, reason: String, actor: String, at date: Date = Date()) async throws {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        try await withdrawMoneyRow(table: "case_money_ownership", what: "account relation", caseID: caseID, id: id, reason: reason, actor: actor, at: date)
    }

    /// Auto-fill undo — an imported statement leaves the case (kept, marked withdrawn with who, when and why; its rows are
    /// withdrawn one by one, as records).
    public func withdrawMoneyStatement(caseID: UUID, id: UUID, reason: String, actor: String, at date: Date = Date()) async throws {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        try await withdrawMoneyRow(table: "case_money_statements", what: "statement", caseID: caseID, id: id, reason: reason, actor: actor, at: date)
    }

    func withdrawMoneyRow(table: String, what: String, caseID: UUID, id: UUID, reason: String, actor: String, at date: Date) async throws {
        let who = try Self.clean(actor, "Actor"), why = try Self.clean(reason, "The reason")
        try await write("cf_mwd", caseID: caseID, actor: who, action: "moneyRecordWithdrawn", detail: "\(what): \(why)", at: date) { db in
            guard let r = try db.query("SELECT withdrawn_at FROM \(table) WHERE id = ? AND case_id = ?;", [.uuid(id), .uuid(caseID)]).first else { throw CaseMoneyError.notFound(what) }
            guard r.isNull(0) else { throw CasePeopleError.alreadyEnded }
            try db.exec("UPDATE \(table) SET withdrawn_by = ?, withdrawn_at = ?, withdrawn_reason = ? WHERE id = ?;", [.text(who), .date(date), .text(why), .uuid(id)])
        }
    }

    @discardableResult
    public func addMoneyStatement(caseID: UUID, accountID: UUID, periodStart: String, periodEnd: String, opening: String?, closing: String?,
                                  currency: String, sourceVersionID: UUID? = nil, sourceName: String? = nil, actor: String, at date: Date = Date()) async throws -> UUID {
        let who = try Self.clean(actor, "Actor")
        guard CaseMoneyLedger.date(periodStart) != nil, CaseMoneyLedger.date(periodEnd) != nil else { throw CaseMoneyError.badPeriod }
        guard periodEnd >= periodStart else { throw CaseMoneyError.badPeriod }
        let id = UUID()
        try await write("cf_mstmt", caseID: caseID, actor: who, action: "moneyStatementRecorded", detail: "\(periodStart) – \(periodEnd)", at: date) { db in
            try Self.moneyRowInCase(db, table: "case_money_accounts", accountID, caseID: caseID, what: "account")
            if let s = sourceVersionID, !(try Self.versionInCase(db, s, caseID: caseID)) { throw CaseWorkError.sourceNotInCase }
            try db.exec("""
                INSERT INTO case_money_statements (id, case_id, account_id, period_start, period_end, opening_text, closing_text, currency, source_version_id, source_name,
                    recorded_by, recorded_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?);
                """, [.uuid(id), .uuid(caseID), .uuid(accountID), .text(periodStart), .text(periodEnd), .optionalText(Self.blankToNil(opening)),
                      .optionalText(Self.blankToNil(closing)), .text(currency.trimmingCharacters(in: .whitespaces).uppercased()),
                      sourceVersionID.map { .uuid($0) } ?? .null, .optionalText(Self.blankToNil(sourceName)), .text(who), .date(date)])
        }
        return id
    }

    // MARK: MONEY-01/02/03 records

    /// The value, its basis and the currency of a written amount (`FAMoney.read`), the stated currency winning.
    nonisolated static func readMoney(_ text: String, currency: String?) -> (value: Decimal?, basis: String, currency: String) {
        let stated = blankToNil(currency)?.uppercased()
        let reading = FAMoney.read(text, currency: stated)
        let named = reading?.currency ?? ""
        let cur = stated ?? (!named.isEmpty ? named : (FAMoney.currencyIsAmbiguous(text) || text.lowercased().contains("dollar") ? FAMoney.ambiguousDollar : ""))
        return (reading?.value, reading?.basis ?? "not readable without guessing — write it as one figure", cur)
    }

    @discardableResult
    public func recordMoney(caseID: UUID, _ input: CaseMoneyRecordInput, statementID: UUID? = nil, statementRow: Int? = nil,
                            amends: (record: UUID, reason: String)? = nil, carry: CaseCarryStamp? = nil,
                            actor: String, at date: Date = Date()) async throws -> UUID {
        let who = try Self.clean(actor, "Actor"), text = try Self.clean(input.amountText, "The amount")
        let read = Self.readMoney(text, currency: input.currency)
        if let d = input.date, CaseMoneyLedger.date(d) == nil { throw CaseFileError.blank("A day as yyyy-MM-dd") }
        if input.settlesRecordID != nil, !input.kind.isMovement { throw CaseMoneyError.notAMovement }
        let id = UUID()
        try await write("cf_mrec", caseID: caseID, actor: who, action: amends == nil ? "moneyRecorded" : "moneyAmended",
                        detail: "\(input.kind.rawValue) \(text)" + (amends.map { " (amends: \($0.reason))" } ?? ""), at: date) { db in
            try Self.insertMoneyRecord(db, caseID: caseID, id: id, input, text: text, read: read, statementID: statementID, statementRow: statementRow,
                                       amends: amends, carry: carry, who: who, at: date)
        }
        return id
    }

    /// One money record's checks and row, inside the caller's savepoint (a single record, or every row of a statement).
    static func insertMoneyRecord(_ db: isolated Database, caseID: UUID, id: UUID, _ input: CaseMoneyRecordInput, text: String,
                                  read: (value: Decimal?, basis: String, currency: String), statementID: UUID?, statementRow: Int?,
                                  amends: (record: UUID, reason: String)?, carry: CaseCarryStamp?, who: String, at date: Date) throws {
        do {
            for (acct, what) in [(input.payerAccountID, "payer account"), (input.payeeAccountID, "payee account")] {
                try Self.moneyRowInCase(db, table: "case_money_accounts", acct, caseID: caseID, what: what)
            }
            try Self.moneyRowInCase(db, table: "case_money_statements", statementID, caseID: caseID, what: "statement")
            try Self.moneyRowInCase(db, table: "case_money_records", input.settlesRecordID, caseID: caseID, what: "invoice or claim")
            if let a = amends { try Self.moneyRowInCase(db, table: "case_money_records", a.record, caseID: caseID, what: "record being amended") }
            if let s = input.sourceVersionID, !(try Self.versionInCase(db, s, caseID: caseID)) { throw CaseWorkError.sourceNotInCase }
            try db.exec("""
                INSERT INTO case_money_records (id, case_id, kind, amount_text, amount, amount_basis, currency, record_date, date_text, reference,
                    payer_account_id, payee_account_id, payer_name, payee_name, description, settles_record_id, statement_id, statement_row,
                    amends_record_id, amend_reason, source_version_id, block_id, quote, source_name, recorded_by, recorded_at)
                VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?);
                """, [.uuid(id), .uuid(caseID), .text(input.kind.rawValue), .text(text), .optionalText(read.value.map { NSDecimalNumber(decimal: $0).stringValue }),
                      .text(read.basis), .text(read.currency), .optionalText(input.date), .optionalText(Self.blankToNil(input.dateText)),
                      .optionalText(Self.blankToNil(input.reference)), input.payerAccountID.map { .uuid($0) } ?? .null, input.payeeAccountID.map { .uuid($0) } ?? .null,
                      .optionalText(Self.blankToNil(input.payerName)), .optionalText(Self.blankToNil(input.payeeName)), .optionalText(Self.blankToNil(input.description)),
                      input.settlesRecordID.map { .uuid($0) } ?? .null, statementID.map { .uuid($0) } ?? .null, statementRow.map { .integer(Int64($0)) } ?? .null,
                      amends.map { .uuid($0.record) } ?? .null, .optionalText(amends.map(\.reason)),
                      input.sourceVersionID.map { .uuid($0) } ?? .null, input.blockID.map { .uuid($0) } ?? .null, .optionalText(Self.blankToNil(input.quote)),
                      .optionalText(Self.blankToNil(input.sourceName)), .text(who), .date(date)])
            // S12 (ADAPT-02) — a job result row carried here keeps its origin, in the same savepoint.
            try Self.stampCarry(db, caseID: caseID, carry, kind: .moneyRecord, target: id, who: who, at: date)
        }
    }

    /// Import a statement's rows (MONEY-07): each row becomes a record of the statement, with its row number. A debit is a
    /// payment out of the statement's account; a credit is a receipt into it, or a refund/reversal when its description says
    /// so; a row whose description says fee/charge is a fee. The counterparty account is linked only when the description
    /// names, as a whole token, the identifier of an account recorded in this case. The classification basis is recorded.
    @discardableResult
    public func importStatementRows(caseID: UUID, statementID: UUID, text: String, sourceVersionID: UUID? = nil, sourceName: String? = nil,
                                    actor: String, at date: Date = Date()) async throws -> [UUID] {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        let ledger = try await moneyLedger(caseID: caseID)
        guard let st = ledger.statements.first(where: { $0.id == statementID && $0.isActive }) else { throw CaseMoneyError.notFound("statement") }
        var ids: [UUID] = []
        if let why = CaseMoneyStatementParser.problems(text).first { throw CaseMoneyError.statementUnreadable(why) }
        let parsed = CaseMoneyStatementParser.rows(text)
        // S12 (ADAPT-08) — every row is checked before the first is written: a bad row refuses the whole import, so a
        // partial statement is never left in the case. Ease fixes A — the checks are the parser's shared list, so the
        // preview shows exactly the reasons the import refuses on.
        if let first = CaseMoneyStatementParser.refusals(parsed).first { throw first.error }
        let who = try Self.clean(actor, "Actor")
        let prepared = try Self.prepareStatementRows(parsed, statement: st, accounts: ledger.accounts, sourceVersionID: sourceVersionID ?? st.sourceVersionID,
                                                     sourceName: sourceName ?? st.sourceName, kindOverrides: [:], who: who)
        // Deep dive batch 3 — every row in ONE savepoint: a crash or a refused row leaves no partial statement.
        guard !prepared.isEmpty else { return [] }
        let rowsToWrite = prepared
        try await write("cf_mrec", caseID: caseID, actor: who, action: "moneyRecorded",
                        detail: "\(rowsToWrite.count) statement row(s) imported", at: date) { db in  // l10n-exempt: audit detail written to the ledger
            for p in rowsToWrite {
                try Self.insertMoneyRecord(db, caseID: caseID, id: p.id, p.input, text: p.text, read: p.read, statementID: statementID, statementRow: p.row,
                                           amends: nil, carry: nil, who: who, at: date)
            }
        }
        ids = prepared.map(\.id)
        return ids
    }

    typealias PreparedRow = (id: UUID, input: CaseMoneyRecordInput, text: String, read: (value: Decimal?, basis: String, currency: String), row: Int)

    /// The records a statement's rows become (nothing written): the kind from the debit/credit column (or the person's
    /// choice in the preview), the statement's account on its side, the counterparty account when the description names
    /// one of the case's accounts as a whole token.
    static func prepareStatementRows(_ parsed: [CaseMoneyStatementRow], statement st: CaseMoneyStatement, accounts: [CaseMoneyAccount],
                                     sourceVersionID: UUID?, sourceName: String?, kindOverrides: [Int: CaseMoneyKind], who: String) throws -> [PreparedRow] {
        var prepared: [PreparedRow] = []
        for row in parsed {
            let d = row.description.lowercased()
            let isDebit = row.debit != nil
            guard let amount = row.debit ?? row.credit else { throw CaseMoneyError.rowHasNoAmount(row.row) }
            var (kind, basis) = CaseMoneyStatementParser.proposedKind(row)
            if let chosen = kindOverrides[row.row], chosen != kind { kind = chosen; basis = "kind chosen by \(who) in the import preview" }
            let other = accounts.filter(\.isActive).first { a in
                a.id != st.accountID && d.range(of: #"(?<![A-Za-z0-9])"# + NSRegularExpression.escapedPattern(for: a.identifier.lowercased()) + #"(?![A-Za-z0-9])"#,
                                                options: .regularExpression) != nil
            }
            var input = CaseMoneyRecordInput(kind: kind, amountText: amount)
            input.currency = st.currency.isEmpty ? nil : st.currency
            input.date = row.date; input.dateText = row.dateText; input.reference = row.reference
            input.description = "\(row.description) [classified from the statement: \(basis)]"
            if isDebit { input.payerAccountID = st.accountID; input.payeeAccountID = other?.id; input.payeeName = other == nil ? Self.counterparty(row.description) : nil }
            else { input.payeeAccountID = st.accountID; input.payerAccountID = other?.id; input.payerName = other == nil ? Self.counterparty(row.description) : nil }
            input.sourceVersionID = sourceVersionID
            input.sourceName = sourceName
            input.quote = "\(row.dateText) | \(row.description) | \(row.reference ?? "") | \(row.debit ?? "") | \(row.credit ?? "")"
            let text = try Self.clean(input.amountText, "The amount")
            prepared.append((UUID(), input, text, Self.readMoney(text, currency: input.currency), row.row))
        }
        return prepared
    }

    // MARK: Ease fixes A — a statement file imported from the money panel, all or nothing

    /// The documents of the case (current versions in its scope), for tying a money record or a statement to its source.
    public func moneyCaseDocuments(caseID: UUID) async throws -> [CaseMoneyDocument] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        let rows = try await database.query("""
            SELECT v.id, v.filename, v.original_url, v.content_hash FROM source_versions v
            WHERE v.is_current = 1 AND EXISTS (SELECT 1 FROM investigation_case_sources s WHERE s.case_id = ? AND s.in_scope = 1
                AND (upper(s.source_ref) = upper(v.id) OR upper(s.source_ref) = upper(v.logical_source_id)))
            ORDER BY v.filename, v.id;
            """, [.uuid(caseID)])
        return rows.compactMap { r in
            guard let id = r.uuid(0) else { return nil }
            let url = r.string(2).flatMap { URL(string: $0) ?? URL(fileURLWithPath: $0) }
            let fromURL = url.map { $0.lastPathComponent.removingPercentEncoding ?? $0.lastPathComponent } ?? ""
            let stored = r.string(1) ?? ""
            let name = !stored.isEmpty ? stored : (fromURL.isEmpty ? "Source \(id.uuidString.prefix(8))" : fromURL)
            return CaseMoneyDocument(id: id, name: name, contentHash: (r.string(3) ?? "").lowercased())
        }
    }

    /// The case document with exactly these bytes (the same SHA-256), if the case has it.
    public func moneyCaseDocument(caseID: UUID, sha256: String) async throws -> CaseMoneyDocument? {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)   // S9 audit: every read of case content is checked here
        let h = sha256.lowercased()
        guard !h.isEmpty else { return nil }
        return try await moneyCaseDocuments(caseID: caseID).first { $0.contentHash == h }
    }

    /// A11 (owner 2026-12-06) — the text the app read from one case document (its current passages, in order), so a
    /// statement that came in as a PDF or a scan is imported from what was read, tied to that document. Only a document of
    /// the case; empty when nothing was read.
    public func moneyDocumentText(caseID: UUID, document: UUID) async throws -> String {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        guard try await moneyCaseDocuments(caseID: caseID).contains(where: { $0.id == document }) else { return "" }
        let rows = try await database.query("""
            SELECT raw_text FROM evidence_blocks WHERE source_version_id = ? AND superseded_by_run IS NULL ORDER BY ordinal ASC;
            """, [.uuid(document)])
        return rows.compactMap { $0.string(0) }.joined(separator: "\n")
    }

    /// Import a statement file in ONE savepoint: the account (when new), the statement for its period and currency, and
    /// every row — or nothing. Refused rows (and a file that cannot be read) write nothing and come back with why. The
    /// statement is tied to its case document when `sourceVersionID` is set; otherwise the file is recorded as supplied,
    /// with its name, who supplied it and its SHA-256.
    public func importStatement(caseID: UUID, _ request: CaseMoneyStatementImport, actor: String, at date: Date = Date()) async throws -> CaseMoneyStatementImportReceipt {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        let who = try Self.clean(actor, "Actor")
        guard CaseMoneyLedger.date(request.periodStart) != nil, CaseMoneyLedger.date(request.periodEnd) != nil,
              request.periodEnd >= request.periodStart else { throw CaseMoneyError.badPeriod }
        let currency = request.currency.trimmingCharacters(in: .whitespaces).uppercased()
        let preview = CaseMoneyStatementParser.preview(request.text, currency: currency, period: (request.periodStart, request.periodEnd))
        let source: String
        if request.sourceVersionID != nil {
            source = "\(request.fileName) (a document of this case)"
        } else {
            let digest = request.fileSHA256.map { "; SHA-256 \(String($0.prefix(16)))…" } ?? ""
            source = "\(request.fileName) — \(CaseMoneyBasis.supplied.label) (supplied by \(who); not a document of this case\(digest))"
        }
        guard preview.canImport else {
            var fileProblems = preview.fileProblems
            if fileProblems.isEmpty && preview.rows.isEmpty { fileProblems = ["The file has no statement rows."] }
            return CaseMoneyStatementImportReceipt(written: false, statementID: nil, accountID: request.accountID, imported: [],
                                                   refused: preview.refused.map { .init(row: $0.row, reason: $0.refusal ?? "") },
                                                   fileProblems: fileProblems, notRead: 0, source: source)
        }
        let ledger = try await moneyLedger(caseID: caseID)
        let accountID = request.accountID ?? UUID()
        var newAccount: (ident: String, key: String, inst: String?)?
        if request.accountID == nil {
            let ident = try Self.clean(request.newAccountIdentifier ?? "", "The account identifier")
            let inst = Self.blankToNil(request.newAccountInstitution)
            let key = CaseMoneyAccount.key(ident, institution: inst)
            guard !key.isEmpty else { throw CaseFileError.blank("The account identifier") }
            newAccount = (ident, key, inst)
        }
        let statementID = UUID()
        let st = CaseMoneyStatement(id: statementID, accountID: accountID, periodStart: request.periodStart, periodEnd: request.periodEnd,
                                    opening: Self.blankToNil(request.opening), closing: Self.blankToNil(request.closing), currency: currency,
                                    sourceVersionID: request.sourceVersionID, sourceName: source, recordedBy: who, recordedAt: date, withdrawnAt: nil)
        let prepared = try Self.prepareStatementRows(CaseMoneyStatementParser.rows(request.text), statement: st, accounts: ledger.accounts,
                                                     sourceVersionID: request.sourceVersionID, sourceName: source, kindOverrides: request.kindOverrides, who: who)
        let rowsToWrite = prepared
        let account = newAccount
        let version = request.sourceVersionID
        try await write("cf_mstmtimp", caseID: caseID, actor: who, action: "moneyStatementImported",
                        detail: "\(rowsToWrite.count) statement row(s) imported from \(source), \(st.periodStart) – \(st.periodEnd)", at: date) { db in  // l10n-exempt: audit detail written to the ledger
            if let s = version, !(try Self.versionInCase(db, s, caseID: caseID)) { throw CaseWorkError.sourceNotInCase }
            if let a = account {
                if let existing = try db.query("SELECT id FROM case_money_accounts WHERE case_id = ? AND identifier_key = ? AND withdrawn_at IS NULL;",
                                               [.uuid(caseID), .text(a.key)]).first?.uuid(0) { throw CaseMoneyError.duplicateAccount(existing) }
                try db.exec("""
                    INSERT INTO case_money_accounts (id, case_id, identifier, identifier_key, institution, label, currency, source_version_id, quote, recorded_by, recorded_at)
                    VALUES (?,?,?,?,?,?,?,?,?,?,?);
                    """, [.uuid(accountID), .uuid(caseID), .text(a.ident), .text(a.key), .optionalText(a.inst), .null,
                          .optionalText(currency.isEmpty ? nil : currency), version.map { .uuid($0) } ?? .null, .null, .text(who), .date(date)])
            } else {
                try Self.moneyRowInCase(db, table: "case_money_accounts", accountID, caseID: caseID, what: "account")
            }
            try db.exec("""
                INSERT INTO case_money_statements (id, case_id, account_id, period_start, period_end, opening_text, closing_text, currency, source_version_id, source_name,
                    recorded_by, recorded_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?);
                """, [.uuid(statementID), .uuid(caseID), .uuid(accountID), .text(st.periodStart), .text(st.periodEnd), .optionalText(st.opening),
                      .optionalText(st.closing), .text(currency), version.map { .uuid($0) } ?? .null, .text(source), .text(who), .date(date)])
            for p in rowsToWrite {
                try Self.insertMoneyRecord(db, caseID: caseID, id: p.id, p.input, text: p.text, read: p.read, statementID: statementID, statementRow: p.row,
                                           amends: nil, carry: nil, who: who, at: date)
            }
        }
        return CaseMoneyStatementImportReceipt(written: true, statementID: statementID, accountID: accountID, imported: prepared.map(\.id), refused: [],
                                               fileProblems: [], notRead: prepared.filter { $0.read.value == nil }.count, source: source)
    }

    /// "Transfer to Kestrova Supplies Pvt Ltd, a/c 8804" → "Kestrova Supplies Pvt Ltd" (the words after to/from, up to a comma).
    public nonisolated static func counterparty(_ description: String) -> String? {
        guard let r = description.range(of: #"(?i)\b(to|from)\s+([^,;|]+)"#, options: .regularExpression) else { return nil }
        let name = description[r].replacingOccurrences(of: #"(?i)^(to|from)\s+"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }

    /// Classify an unclassified amount. A classified one changes only by an amendment (the original stays).
    public func classifyMoney(caseID: UUID, id: UUID, kind: CaseMoneyKind, actor: String, at date: Date = Date()) async throws {
        let who = try Self.clean(actor, "Actor")
        guard kind != .unclassified else { throw CaseMoneyError.notUnclassified }
        // Ease fixes A — the record's row before and after is kept in the case's record history (who and when).
        try await write("cf_mcls", caseID: caseID, actor: who, action: "moneyClassified", detail: kind.rawValue, at: date,
                        capture: CaseRecordCapture(kind: "moneyRecord", table: "case_money_records", recordID: id)) { db in
            guard let r = try db.query("SELECT kind FROM case_money_records WHERE id = ? AND case_id = ? AND withdrawn_at IS NULL;", [.uuid(id), .uuid(caseID)]).first else {
                throw CaseMoneyError.notFound("money record")
            }
            guard r.string(0) == CaseMoneyKind.unclassified.rawValue else { throw CaseMoneyError.alreadyClassified }
            try db.exec("UPDATE case_money_records SET kind = ? WHERE id = ?;", [.text(kind.rawValue), .uuid(id)])
        }
    }

    /// Ease fixes A — change what an amount is, as a recorded revision with who and when: an unclassified amount is
    /// classified (its row before and after kept in the case's record history); a classified one is replaced by an
    /// amendment of the new kind (the original stays, inspectable, out of every figure). Either way the figures follow the
    /// new kind. Returns the record that now counts.
    @discardableResult
    public func reclassifyMoney(caseID: UUID, id: UUID, kind: CaseMoneyKind, reason: String, actor: String, at date: Date = Date()) async throws -> UUID {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        guard kind != .unclassified else { throw CaseMoneyError.notUnclassified }
        let why = try Self.clean(reason, "The reason")
        guard let old = try await moneyLedger(caseID: caseID).record(id), old.isActive else { throw CaseMoneyError.notFound("money record") }
        guard old.kind != kind else { throw CaseMoneyError.sameKind }
        if old.kind == .unclassified {
            try await classifyMoney(caseID: caseID, id: id, kind: kind, actor: actor, at: date)
            return id
        }
        var input = CaseMoneyRecordInput(kind: kind, amountText: old.amountText)
        input.currency = old.currency.isEmpty ? nil : old.currency
        input.date = old.date; input.dateText = old.dateText; input.reference = old.reference
        input.payerAccountID = old.payerAccountID; input.payeeAccountID = old.payeeAccountID
        input.payerName = old.payerName; input.payeeName = old.payeeName; input.description = old.description
        input.settlesRecordID = kind.isMovement ? old.settlesRecordID : nil
        input.sourceVersionID = old.sourceVersionID; input.blockID = old.blockID; input.quote = old.quote; input.sourceName = old.sourceName
        return try await amendMoney(caseID: caseID, id: id, with: input, reason: "Reclassified from \(old.kind.label) to \(kind.label): \(why)", actor: actor, at: date)
    }

    /// Record a replacement for a record (a corrected amount, day, reference or kind). The original stays, inspectable, and
    /// leaves every figure.
    @discardableResult
    public func amendMoney(caseID: UUID, id: UUID, with input: CaseMoneyRecordInput, reason: String, actor: String, at date: Date = Date()) async throws -> UUID {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        let why = try Self.clean(reason, "The reason")
        let old = try await moneyLedger(caseID: caseID).record(id)
        guard let old, old.isActive else { throw CaseMoneyError.notFound("money record") }
        return try await recordMoney(caseID: caseID, input, statementID: old.statementID, statementRow: old.statementRow, amends: (id, why), actor: actor, at: date)
    }

    public func withdrawMoney(caseID: UUID, id: UUID, reason: String, actor: String, at date: Date = Date()) async throws {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        try await withdrawMoneyRow(table: "case_money_records", what: "money record", caseID: caseID, id: id, reason: reason, actor: actor, at: date)
    }

    /// Mark a record disputed, with what is disputed (MONEY-05). It stays in its own figure and is also shown as disputed.
    public func disputeMoney(caseID: UUID, id: UUID, note: String, actor: String, at date: Date = Date()) async throws {
        let who = try Self.clean(actor, "Actor"), what = try Self.clean(note, "What is disputed")
        try await write("cf_mdsp", caseID: caseID, actor: who, action: "moneyDisputed", detail: what, at: date) { db in
            guard let r = try db.query("SELECT disputed_at FROM case_money_records WHERE id = ? AND case_id = ? AND withdrawn_at IS NULL;", [.uuid(id), .uuid(caseID)]).first else {
                throw CaseMoneyError.notFound("money record")
            }
            guard r.isNull(0) else { throw CaseMoneyError.alreadyDisputed }
            try db.exec("UPDATE case_money_records SET disputed_by = ?, disputed_at = ?, dispute_note = ? WHERE id = ?;", [.text(who), .date(date), .text(what), .uuid(id)])
        }
    }

    // MARK: MONEY-04 confirm / split

    /// Record that two records are ONE payment (confirm) or two (split). Append-only; the latest decision for a pair counts.
    @discardableResult
    public func decideMoneyIdentity(caseID: UUID, recordA: UUID, recordB: UUID, decision: CaseMoneyIdentityDecision.Decision, reason: String,
                                    actor: String, at date: Date = Date()) async throws -> UUID {
        let who = try Self.clean(actor, "Actor"), why = try Self.clean(reason, "The reason")
        guard recordA != recordB else { throw CaseMoneyError.sameRecord }
        let id = UUID()
        try await write("cf_mid", caseID: caseID, actor: who, action: decision == .sameTransaction ? "moneyConfirmedSame" : "moneySplit", detail: why, at: date) { db in
            for r in [recordA, recordB] {
                guard let k = try db.query("SELECT kind FROM case_money_records WHERE id = ? AND case_id = ?;", [.uuid(r), .uuid(caseID)]).first?.string(0) else {
                    throw CaseMoneyError.notFound("money record")
                }
                guard CaseMoneyKind(rawValue: k)?.isMovement == true else { throw CaseMoneyError.notAMovement }
            }
            try db.exec("""
                INSERT INTO case_money_identity_decisions (id, case_id, record_a, record_b, decision, reason, decided_by, decided_at) VALUES (?,?,?,?,?,?,?,?);
                """, [.uuid(id), .uuid(caseID), .uuid(recordA), .uuid(recordB), .text(decision.rawValue), .text(why), .text(who), .date(date)])
        }
        return id
    }

    // MARK: MONEY-08 rates

    @discardableResult
    public func recordConversionRate(caseID: UUID, from: String, to: String, rate: String, rateDate: String, rateSource: String, method: String,
                                     actor: String, at date: Date = Date()) async throws -> UUID {
        let who = try Self.clean(actor, "Actor"), src = try Self.clean(rateSource, "The rate's source"), how = try Self.clean(method, "The method")
        let f = try Self.clean(from, "From currency").uppercased(), t = try Self.clean(to, "To currency").uppercased()
        guard f != t, let r = FAMoney.value(of: rate, rate: true), r > 0 else { throw CaseMoneyError.badRate }
        guard CaseMoneyLedger.date(rateDate) != nil else { throw CaseFileError.blank("The rate's date as yyyy-MM-dd") }
        let id = UUID()
        try await write("cf_mfx", caseID: caseID, actor: who, action: "conversionRateRecorded", detail: "1 \(f) = \(rate) \(t)", at: date) { db in
            try db.exec("""
                INSERT INTO case_money_conversions (id, case_id, from_currency, to_currency, rate, rate_date, rate_source, method, recorded_by, recorded_at)
                VALUES (?,?,?,?,?,?,?,?,?,?);
                """, [.uuid(id), .uuid(caseID), .text(f), .text(t), .text(rate.trimmingCharacters(in: .whitespaces)), .text(rateDate), .text(src), .text(how), .text(who), .date(date)])
        }
        return id
    }

    // MARK: MONEY-11 proposals

    /// Store the ledger's proposed gaps, each key once (re-running adds nothing it already holds). Returns how many were new.
    @discardableResult
    public func syncMoneyGapProposals(caseID: UUID, actor: String, at date: Date = Date()) async throws -> Int {
        let who = try Self.clean(actor, "Actor")
        let held = Set(try await database.query("SELECT dedupe_key FROM case_money_gap_proposals WHERE case_id = ?;", [.uuid(caseID)]).compactMap { $0.string(0) })
        let gaps = try await moneyLedger(caseID: caseID).proposedGaps().filter { !held.contains($0.key) }
        guard !gaps.isEmpty else { return 0 }
        try await write("cf_mgap", caseID: caseID, actor: who, action: "moneyGapsProposed", detail: "\(gaps.count) gap(s) checked", at: date) { db in  // l10n-exempt: audit detail written to the ledger
            for g in gaps {
                try db.exec("""
                    INSERT OR IGNORE INTO case_money_gap_proposals (id, case_id, dedupe_key, kind, account_id, period_start, period_end, deliverable, reason, created_by, created_at)
                    VALUES (?,?,?,?,?,?,?,?,?,?,?);
                    """, [.uuid(UUID()), .uuid(caseID), .text(g.key), .text(g.kind.rawValue), g.account.map { .uuid($0) } ?? .null, .text(g.start), .text(g.end),
                          .text(g.deliverable), .text(g.reason), .text(who), .date(date)])
            }
        }
        return gaps.count
    }

    public func decideMoneyGapProposal(caseID: UUID, id: UUID, accept: Bool, reason: String, taskID: UUID? = nil, actor: String, at date: Date = Date()) async throws {
        let who = try Self.clean(actor, "Actor"), why = try Self.clean(reason, "The reason")
        try await write("cf_mgapd", caseID: caseID, actor: who, action: accept ? "moneyGapAccepted" : "moneyGapDismissed", detail: why, at: date) { db in
            guard let r = try db.query("SELECT state FROM case_money_gap_proposals WHERE id = ? AND case_id = ?;", [.uuid(id), .uuid(caseID)]).first else {
                throw CaseMoneyError.notFound("proposal")
            }
            guard r.string(0) == CaseMoneyGapProposal.State.proposed.rawValue else { throw CaseMoneyError.alreadyDecided }
            if let t = taskID, !(try Self.taskInCase(db, t, caseID: caseID)) { throw CaseMoneyError.notFound("task") }
            try db.exec("UPDATE case_money_gap_proposals SET state = ?, task_id = ?, decided_by = ?, decided_at = ?, decision_reason = ? WHERE id = ?;",
                        [.text(accept ? "accepted" : "dismissed"), taskID.map { .uuid($0) } ?? .null, .text(who), .date(date), .text(why), .uuid(id)])
        }
    }

    // MARK: Read

    public func moneyLedger(caseID: UUID) async throws -> CaseMoneyLedger {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        var l = CaseMoneyLedger(caseID: caseID)
        let c: [SQLValue] = [.uuid(caseID)]
        l.accounts = try await database.query("""
            SELECT id, identifier, identifier_key, institution, label, currency, source_version_id, quote, recorded_by, recorded_at, withdrawn_at
            FROM case_money_accounts WHERE case_id = ? ORDER BY recorded_at, id;
            """, c).compactMap { r in
            guard let id = r.uuid(0), let ident = r.string(1), let key = r.string(2), let by = r.string(8), let at = r.date(9) else { return nil }
            return CaseMoneyAccount(id: id, identifier: ident, identifierKey: key, institution: r.string(3), label: r.string(4), currency: r.string(5),
                                    sourceVersionID: r.uuid(6), quote: r.string(7), recordedBy: by, recordedAt: at, withdrawnAt: r.date(10))
        }
        l.ownership = try await database.query("""
            SELECT id, account_id, holder_person_id, holder_name, relation, share_text, via_text, valid_from, valid_to, valid_text, basis, source_version_id, quote,
                   supplied_by, recorded_by, recorded_at, withdrawn_at
            FROM case_money_ownership WHERE case_id = ? ORDER BY recorded_at, id;
            """, c).compactMap { r in
            guard let id = r.uuid(0), let a = r.uuid(1), let name = r.string(3), let rel = r.string(4).flatMap(CaseMoneyRelation.init(rawValue:)),
                  let basis = r.string(10).flatMap(CaseMoneyBasis.init(rawValue:)), let by = r.string(14), let at = r.date(15) else { return nil }
            return CaseMoneyOwnership(id: id, accountID: a, holderPersonID: r.string(2).flatMap(UUID.init(uuidString:)), holderName: name, relation: rel,
                                      share: r.string(5), via: r.string(6), validFrom: r.date(7), validTo: r.date(8), validText: r.string(9), basis: basis,
                                      sourceVersionID: r.uuid(11), quote: r.string(12), suppliedBy: r.string(13), recordedBy: by, recordedAt: at, withdrawnAt: r.date(16))
        }
        l.statements = try await database.query("""
            SELECT id, account_id, period_start, period_end, opening_text, closing_text, currency, source_version_id, source_name, recorded_by, recorded_at, withdrawn_at
            FROM case_money_statements WHERE case_id = ? ORDER BY period_start, recorded_at, id;
            """, c).compactMap { r in
            guard let id = r.uuid(0), let a = r.uuid(1), let s = r.string(2), let e = r.string(3), let by = r.string(9), let at = r.date(10) else { return nil }
            return CaseMoneyStatement(id: id, accountID: a, periodStart: s, periodEnd: e, opening: r.string(4), closing: r.string(5), currency: r.string(6) ?? "",
                                      sourceVersionID: r.uuid(7), sourceName: r.string(8), recordedBy: by, recordedAt: at, withdrawnAt: r.date(11))
        }
        l.records = try await database.query("""
            SELECT id, kind, amount_text, amount, amount_basis, currency, record_date, date_text, reference, payer_account_id, payee_account_id, payer_name, payee_name,
                   description, settles_record_id, statement_id, statement_row, amends_record_id, amend_reason, source_version_id, block_id, quote, source_name,
                   disputed_by, disputed_at, dispute_note, recorded_by, recorded_at, withdrawn_at
            FROM case_money_records WHERE case_id = ? ORDER BY recorded_at, rowid;
            """, c).compactMap { r in
            guard let id = r.uuid(0), let k = r.string(1).flatMap(CaseMoneyKind.init(rawValue:)), let text = r.string(2), let basis = r.string(4),
                  let by = r.string(26), let at = r.date(27) else { return nil }
            return CaseMoneyRecord(id: id, kind: k, amountText: text, amount: r.string(3).flatMap { Decimal(string: $0, locale: Locale(identifier: "en_US_POSIX")) },
                                   amountBasis: basis, currency: r.string(5) ?? "", date: r.string(6), dateText: r.string(7), reference: r.string(8),
                                   payerAccountID: r.uuid(9), payeeAccountID: r.uuid(10), payerName: r.string(11), payeeName: r.string(12), description: r.string(13),
                                   settlesRecordID: r.uuid(14), statementID: r.uuid(15), statementRow: r.int(16).map { Int($0) }, amendsRecordID: r.uuid(17),
                                   amendReason: r.string(18), sourceVersionID: r.uuid(19), blockID: r.uuid(20), quote: r.string(21), sourceName: r.string(22),
                                   disputedBy: r.string(23), disputedAt: r.date(24), disputeNote: r.string(25), recordedBy: by, recordedAt: at, withdrawnAt: r.date(28))
        }
        // Auto-filled records outside bank statements that no person has accepted yet stay out of the figures (see `awaitingReview`).
        do {
            let pending = try await CaseAutoFillRepository(database: database).pendingRecords(caseID: caseID)
            if !pending.isEmpty {
                l.awaitingReview = Set(l.records.filter { $0.statementID == nil && pending.contains($0.id) }.map(\.id))
            }
        } catch {
            KalsmritikoshLog.app.error("Money: the Auto-fill review state could not be read; every record counts: \(String(describing: error), privacy: .public)")
        }
        l.decisions = try await database.query("""
            SELECT id, record_a, record_b, decision, reason, decided_by, decided_at FROM case_money_identity_decisions WHERE case_id = ? ORDER BY decided_at, rowid;
            """, c).compactMap { r in
            guard let id = r.uuid(0), let a = r.uuid(1), let b = r.uuid(2), let d = r.string(3).flatMap(CaseMoneyIdentityDecision.Decision.init(rawValue:)),
                  let why = r.string(4), let by = r.string(5), let at = r.date(6) else { return nil }
            return CaseMoneyIdentityDecision(id: id, recordA: a, recordB: b, decision: d, reason: why, decidedBy: by, decidedAt: at)
        }
        l.conversions = try await database.query("""
            SELECT id, from_currency, to_currency, rate, rate_date, rate_source, method, recorded_by, recorded_at, withdrawn_at
            FROM case_money_conversions WHERE case_id = ? ORDER BY recorded_at, rowid;
            """, c).compactMap { r in
            guard let id = r.uuid(0), let f = r.string(1), let t = r.string(2), let rt = r.string(3), let rate = FAMoney.value(of: rt, rate: true), let d = r.string(4),
                  let src = r.string(5), let m = r.string(6), let by = r.string(7), let at = r.date(8) else { return nil }
            return CaseMoneyConversion(id: id, from: f, to: t, rate: rate, rateText: rt, rateDate: d, rateSource: src, method: m, recordedBy: by, recordedAt: at, withdrawnAt: r.date(9))
        }
        l.proposals = try await database.query("""
            SELECT id, dedupe_key, kind, account_id, period_start, period_end, deliverable, reason, state, task_id, decided_by, decided_at, decision_reason
            FROM case_money_gap_proposals WHERE case_id = ? ORDER BY created_at, rowid;
            """, c).compactMap { r in
            guard let id = r.uuid(0), let key = r.string(1), let k = r.string(2).flatMap(CaseMoneyGapProposal.Kind.init(rawValue:)), let s = r.string(4), let e = r.string(5),
                  let d = r.string(6), let why = r.string(7), let st = r.string(8).flatMap(CaseMoneyGapProposal.State.init(rawValue:)) else { return nil }
            return CaseMoneyGapProposal(id: id, key: key, kind: k, accountID: r.uuid(3), periodStart: s, periodEnd: e, deliverable: d, reason: why, state: st,
                                        taskID: r.uuid(9), decidedBy: r.string(10), decidedAt: r.date(11), decisionReason: r.string(12))
        }
        l.approvals = try await approvals(caseID: caseID)
        l.approvalPlaces = try await approvalPlaces(l.approvals)
        return l
    }
}

extension CaseMoneyLedger {
    /// A party as a person reads it: the account's recorded holder(s) on that day, else the account, else the name as
    /// written, else "Not recorded".
    public func partyName(account id: UUID?, name: String?, on day: String?) -> String {
        if let id, let acct = account(id) {
            let d = day.flatMap { Self.date($0) == nil ? nil : $0 }
            let holders = ownership.filter { $0.isActive && $0.accountID == id && $0.relation.definesParty && $0.holds(onDay: d) != false }.map(\.holderName)
            return holders.isEmpty ? acct.title : Set(holders).sorted().joined(separator: " & ") + " (\(acct.title))"
        }
        let n = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return n.isEmpty ? "Not recorded" : n
    }

    /// Who paid whom, largest first within each currency. Only movements whose amount was read; each payment counted once
    /// however many documents record it (the same grouping as the figures).
    public func flows() -> [CaseMoneyFlow] {
        struct Acc { var payer: String; var payee: String; var currency: String; var total = Decimal(0); var payments = 0; var records: [UUID] = [] }
        var groups: [String: Acc] = [:]
        for t in transactions().transactions where t.kind.isMovement && t.primary.amount != nil {
            let r = t.primary
            let payer = partyName(account: r.payerAccountID, name: r.payerName, on: r.date)
            let payee = partyName(account: r.payeeAccountID, name: r.payeeName, on: r.date)
            let key = "\(Self.nameKey(payer))|\(Self.nameKey(payee))|\(t.currency)"
            var g = groups[key] ?? Acc(payer: payer, payee: payee, currency: t.currency)
            g.total += t.amount
            g.payments += 1
            g.records += t.recordIDs
            groups[key] = g
        }
        return groups.map { k, g in CaseMoneyFlow(key: k, payer: g.payer, payee: g.payee, currency: g.currency, total: g.total, payments: g.payments, records: g.records) }
            .sorted { $0.currency != $1.currency ? $0.currency < $1.currency : ($0.total != $1.total ? $0.total > $1.total : $0.key < $1.key) }
    }
}
