//
//  FAMoney.swift
//  Kalsmritikosh
//
//  Final brief §3.4 — the forensic schedule's arithmetic. An amount the case mentions is a CANDIDATE
//  until the accountant classifies it: an invoice total, a claim, a reserve or a balance is not a
//  movement of money. Money is a Decimal with an explicit currency (₹, $, €, £ or a code); totals are
//  per currency, never mixed. One transaction filed in two documents (same date, amount, account,
//  parties and reference) counts once; two payments of the same amount are two payments. Gross
//  movements, money returned (refunds, reversals) and the net are kept apart, and each account's
//  stated opening/closing balances reconcile against the schedule, with missing periods shown.
//
//  Pure value code; no I/O.
//

import Foundation

// FAKind and FAMoney live in SyncCore/CaseDomain/CaseMoney.swift (shared with the iPhone/iPad app, iOS instructions
// 2026-12-13 §7: one version of each calculation). The schedule's reconciliation types stay here.

/// One account's stated balances for a period, reconciled against the schedule.
public struct FAReconciliation: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID = UUID()
    public var account: String = ""
    public var periodStart: String = ""   // yyyy-MM-dd
    public var periodEnd: String = ""     // yyyy-MM-dd
    public var opening: String = ""
    public var closing: String = ""
    public var currency: String = ""
    public var sourceDoc: String = ""     // the statement the balances come from
    public init() {}
}

/// The schedule's arithmetic, per currency.
public struct FAScheduleSummary: Equatable, Sendable {
    /// MONEY-06 — the calculation rules, so following money through several accounts never inflates a
    /// total: GROSS is money that left the traced funds for the first time — payments and fees whose payer
    /// had not itself received that money earlier in the schedule. A payment by a party that earlier
    /// received a scheduled payment (in the same currency) is an ONWARD hop of money already counted: shown,
    /// never added again. A "transfer between accounts" moves money between the traced party's own
    /// accounts: shown as INTERNAL, never added to gross. Net = gross − returned.
    public struct Totals: Equatable, Sendable {
        public var gross = Decimal(0)      // first-hop payments and fees out of the traced funds
        public var returned = Decimal(0)   // refunds, reversals
        public var receipts = Decimal(0)   // money into the traced account
        public var onward = Decimal(0)     // later hops of money already in gross (not added)
        public var internalTransfers = Decimal(0)   // between the traced party's own accounts (not added)
        public var net: Decimal { gross - returned }
    }
    /// Rows shown as onward hops / internal transfers (MONEY-06), not added to gross.
    public var onwardRows: [UUID] = []
    public var internalRows: [UUID] = []
    public var byCurrency: [String: Totals] = [:]
    /// Rows not counted: not classified, not a movement, a duplicate copy, or no readable amount.
    public var unclassified: [UUID] = []
    public var notMovements: [UUID] = []
    public var duplicateCopies: [(row: UUID, of: UUID)] = []
    /// Look alike but carry no transaction reference: COUNTED, flagged for the person to decide.
    public var possibleDuplicates: [(row: UUID, of: UUID)] = []
    public var unreadable: [UUID] = []
    /// Movements whose currency is not stated (or stated ambiguously): counted under "currency not
    /// stated", and they block an approved schedule.
    public var currencyUnstated: [UUID] = []

    public static func == (a: Self, b: Self) -> Bool {
        a.byCurrency == b.byCurrency && a.unclassified == b.unclassified && a.notMovements == b.notMovements
            && a.unreadable == b.unreadable && a.duplicateCopies.map(\.row) == b.duplicateCopies.map(\.row)
    }
}

/// A reconciliation's result: what the schedule says the closing balance should be.
public struct FAReconciliationResult: Equatable, Sendable {
    public let id: UUID
    public let expectedClosing: Decimal?
    public let stated: Decimal?
    /// Why this reconciliation cannot be relied on (unknown account or currency, unreadable balance,
    /// movements of the account that could not be placed). Empty: it can.
    public var unresolved: [String] = []
    /// The statement's currency (for display at that currency's precision).
    public var currency: String = ""
    public var difference: Decimal? { unresolved.isEmpty ? expectedClosing.flatMap { e in stated.map { $0 - e } } : nil }
}
