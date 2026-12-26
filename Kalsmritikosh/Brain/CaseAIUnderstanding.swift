//
//  CaseAIUnderstanding.swift
//  Kalsmritikosh
//
//  AI split AI-48 (owner 2026-11-23) — understanding moves to the AI. The AI's quote-checked records (case_ai_records, the
//  case picture and the records written while answering) are what the case's understanding consumers read: people and their
//  roles, organisations, dated events, statements (who said what), relationships, conflicts, money (the AI classifies, the
//  app sums), merge decisions (the app proposes alias candidates, the AI decides) and fact status. The app does only the exact
//  work here: sorting by date, sums per currency (CaseAgent.sum), counting. Nothing here guesses or calls a model.
//
//  The rule extractors stay as a search index and hints; while a case has AI records, the rule output is not shown as truth.
//  RetiredPaths.ruleUnderstanding on restores the rule deciders.
//

import Foundation

public nonisolated enum CaseAIUnderstanding {

    /// Whether the rule understanding still decides (the retired path switched back on).
    public static var rulesDecide: Bool { RetiredPaths.isOn(.ruleUnderstanding) }

    // MARK: - People and organisations (roles)

    public struct Party: Sendable, Equatable, Identifiable {
        public var id: String { key }
        public let key: String
        public let name: String
        /// person, organisation, place, account, other — as the AI typed it.
        public let type: String
        /// The roles in the AI's words, in order recorded.
        public let roles: [String]
        /// The AI's role kinds (CasePersonRoleKind raw values).
        public let roleKinds: [String]
        /// Other spellings the AI said are the same (each written in a case document).
        public let alsoWrittenAs: [String]
        public let records: [UUID]
    }

    static func key(_ s: String) -> String { VerifiedRecordExtractor.normalized(s) }

    /// Every person, organisation, place and account the AI recorded, one per name (its other spellings joined to it).
    public static func parties(_ records: [CaseAIRecord]) -> [Party] {
        var order: [String] = [], byKey: [String: (name: String, type: String, roles: [String], kinds: [String], aliases: [String], ids: [UUID])] = [:]
        var aliasOf: [String: String] = [:]
        for r in records where r.kind == .entity {
            let k = aliasOf[key(r.text)] ?? key(r.text)
            var e = byKey[k] ?? (r.text, r.entityType ?? "other", [], [], [], [])
            if let role = r.role, !role.isEmpty, !e.roles.contains(role) { e.roles.append(role) }
            if let kind = r.relation, !e.kinds.contains(kind) { e.kinds.append(kind) }
            for a in r.supporting where !e.aliases.contains(a) && key(a) != k {
                e.aliases.append(a); aliasOf[key(a)] = k
            }
            e.ids.append(r.id)
            if byKey[k] == nil { order.append(k) }
            byKey[k] = e
        }
        return order.compactMap { k in
            byKey[k].map { Party(key: k, name: $0.name, type: $0.type, roles: $0.roles, roleKinds: $0.kinds, alsoWrittenAs: $0.aliases, records: $0.ids) }
        }
    }

    public static func people(_ records: [CaseAIRecord]) -> [Party] { parties(records).filter { $0.type == "person" } }
    public static func organisations(_ records: [CaseAIRecord]) -> [Party] { parties(records).filter { $0.type == "organisation" } }

    // MARK: - Events (timeline, history and story)

    public static func sortKey(_ dateText: String?) -> (Int, Int, Int) {
        let d = dateText.flatMap { VerifiedAnswerComposer.values(in: $0).dates.first }
        return (d?.year ?? 9_999, d?.month ?? 13, d?.day ?? 32)
    }

    /// The AI's dated events, earliest first (undated last), with the app reading each date exactly as written.
    public static func timeline(_ records: [CaseAIRecord]) -> [CaseAIRecord] {
        records.filter { $0.kind == .event }.sorted { a, b in
            let ka = sortKey(a.dateText), kb = sortKey(b.dateText)
            return ka != kb ? ka < kb : a.createdAt < b.createdAt
        }
    }

    /// The case's story as the AI's dated events in order — one line each, with its quote (the history / dossier text).
    public static func story(_ records: [CaseAIRecord]) -> [String] {
        timeline(records).map { "\($0.dateText ?? "undated") — \($0.text) (\u{201C}\(($0.quote ?? "").prefix(200))\u{201D}; \(CaseAIRecord.checkedLabel))" }
    }

    public static func relationships(_ records: [CaseAIRecord]) -> [CaseAIRecord] { records.filter { $0.kind == .relationship } }
    public static func conflicts(_ records: [CaseAIRecord]) -> [CaseAIRecord] { records.filter { $0.kind == .conflict } }
    /// Statements: the facts the AI recorded (who said what is in the fact's text, its quote and document).
    public static func statements(_ records: [CaseAIRecord]) -> [CaseAIRecord] {
        records.filter { $0.kind == .fact && $0.entityType != CaseAIRecord.moneyType }
    }

    // MARK: - Fact status

    public enum FactStatus: String, Sendable { case foundByAI = "found by AI, quote checked", inConflict = "in conflict (both quotes checked)", hypothesis = "AI hypothesis — not a finding" }

    /// A record's status as shown: a fact or money record whose quote is a side of a recorded conflict is "in conflict".
    public static func status(of r: CaseAIRecord, in records: [CaseAIRecord]) -> FactStatus {
        if r.kind == .hypothesis { return .hypothesis }
        let q = key(r.quote ?? "")
        let conflicted = !q.isEmpty && conflicts(records).contains { key($0.quote ?? "") == q || key($0.quoteB ?? "") == q }
        return conflicted ? .inConflict : .foundByAI
    }

    // MARK: - Money (the AI classifies, the app sums)

    public struct MoneyFigure: Sendable, Equatable {
        public let figure: String
        /// The app's exact sum ("INR 50,000 + INR 50,000 = INR 100,000"), nil when no record holds the figure.
        public let sum: String?
        public let totals: [String: Decimal]
        public let records: [UUID]
    }

    public struct Money: Sendable, Equatable {
        public let records: [CaseAIRecord]
        public let figures: [MoneyFigure]
        /// Accuracy F2 — each party's own in, out and kept.
        public var flows: [PartyFlow] = []
        public var isEmpty: Bool { records.isEmpty }
    }

    static let paidKinds: Set<String> = ["payment", "transfer"]
    static let returnedKinds: Set<String> = ["refund", "reversal"]

    /// The AI's money records and the app's figures: paid (payments, transfers), received, returned (refunds, reversals) and
    /// fees. Mentions (invoice, claim, balance, estimate …) are listed, never added into a movement figure. Each figure is
    /// CaseAgent.sum over the amounts as written.
    /// Accuracy F2 (FAIR3 root cause, 2026-11-25): the cross-party "Net outflow" (paid + fees − returned over EVERY party —
    /// harbor's 180,000 + 95,000 − 60,000 mixed three payers) is gone; `flows` gives each party's own in, out and kept.
    public static func money(_ records: [CaseAIRecord]) -> Money {
        let m = records.filter { $0.kind == .fact && $0.entityType == CaseAIRecord.moneyType }
        func amounts(_ kinds: Set<String>) -> [CaseAIRecord] { m.filter { kinds.contains($0.role ?? "") } }
        func figure(_ name: String, plus: [CaseAIRecord], minus: [CaseAIRecord] = []) -> MoneyFigure {
            let s = CaseAgent.sum(plus: plus.compactMap(\.relation), minus: minus.compactMap(\.relation))
            return MoneyFigure(figure: name, sum: s?.expression, totals: s?.totals ?? [:], records: (plus + minus).map(\.id))
        }
        let paid = amounts(paidKinds), fees = amounts(["fee"]), returned = amounts(returnedKinds), received = amounts(["receipt"])
        let figures = [figure("Paid", plus: paid), figure("Received", plus: received), figure("Returned", plus: returned), figure("Fees", plus: fees)]
        return Money(records: m, figures: figures.filter { $0.sum != nil }, flows: partyFlows(records))
    }

    // MARK: - Accuracy F2: each party's own money (the AI classified who paid whom; the app sums per party)

    /// One party's money: what came in, what went out, what it kept (in − out), each the app's exact sum per currency, and
    /// the balances its documents quote. Built from the AI's money movements (payment, transfer, receipt, refund, reversal,
    /// fee) by their `from` (payer) and `to` (payee).
    /// Accuracy G1 (FAIR4 §5 item 3, 2026-11-25): one transfer recorded in several documents (the sender's statement, the
    /// receiver's statement, a ledger) counts ONCE (`Movement`, listing every document); currencies are never mixed.
    public struct PartyFlow: Sendable, Equatable {
        /// The name as the AI first wrote it, and every other way it was written for this party.
        public let name: String
        public let names: [String]
        /// Account tails written with the name ("****2218" → "2218").
        public let accounts: [String]
        public let moneyIn: String?
        public let moneyOut: String?
        /// in − out, only when the party both received and paid out.
        public let kept: String?
        public let keptTotals: [String: Decimal]
        public let inTotals: [String: Decimal]
        public let outTotals: [String: Decimal]
        /// "30/09/2026 1,800,000.00 (closing balance)" — balance records naming the party.
        public let balances: [String]
        public let records: [UUID]
        public let documents: [UUID]
        /// Accuracy G1 — the de-duplicated movements in and out.
        public var incoming: [Movement] = []
        public var outgoing: [Movement] = []
        public var isIntermediary: Bool { moneyIn != nil && moneyOut != nil }
    }

    /// Accuracy G1 — one money movement, however many documents record it.
    public struct Movement: Sendable, Equatable {
        public let value: Decimal
        /// ISO code, "?<symbol>" for an unclear symbol, "" for none named anywhere in the case.
        public let currency: String
        /// The date as the app read it (each document's own day/month order), nil when undated or unreadable.
        public let date: String?
        public let reference: String?
        public let records: [UUID]
        public let documents: [UUID]
        /// The amount as a sum term ("EUR 600,000").
        public var term: String { CaseAgent.format(value, currency.isEmpty ? nil : currency) }
        /// Accuracy D3b — an undated movement that two or more dated movements of the same amount and parties could be: their
        /// dates and documents. Accuracy E15 (FAIR9 hard-vantage q1, 2026-11-29): such a movement is listed but NOT counted in
        /// the party's totals (`notCounted`) — counting it made "kept" figures false (one release counted three times); the
        /// AI and the person decide, and the line says so.
        public var maybeSameAsDates: [String] = []
        public var maybeSameAsDocuments: [UUID] = []
        public var notCounted: Bool = false
        /// Accuracy E20 (FAIR10 intl5-barclays q1) — the stated total this undated movement is one itemised part of ("GBP
        /// 11,700,000"): listed, not counted, because the total already counts it.
        public var partOfTotal: String?
        /// Accuracy E23 (FAIR11 mix6-bec q2) — one of two or more documents' differing statements of the same total between
        /// the same parties: listed, not counted (adding them counts one total twice).
        public var restatedTotal: Bool = false
        /// L4 (FAIR12-LIVE intl5-barclays q1, 2026-12-12) — the amount is written as a bound or an approximation ("more than
        /// £13.9 million", "at least £1.545 million", "about"): it is listed and summed as written, but no "kept" figure is
        /// computed from it (in − out of two bounds is not what the party kept).
        public var bound: Bool = false
    }

    /// L4 — a money record's amount written as a bound or an approximation, not an exact figure.
    static func isBoundAmount(_ written: String?) -> Bool {
        guard let written else { return false }
        let pattern = #"(?i)(?<![\p{L}])(more\s+than|over|at\s+least|in\s+excess\s+of|upwards\s+of|almost|nearly|about|around|approximately|approx\.?|roughly|some|up\s+to|under|less\s+than|just\s+over|just\s+under|circa|c\.|~|>|<|≈)(?![\p{L}])"#
        return written.range(of: pattern, options: .regularExpression) != nil
    }

    /// L4 (FAIR12-LIVE intl5-barclays q1) — words that only say WHICH of a holder's accounts ("Oldcoft Ltd current account",
    /// "Oldcoft Ltd Euro account", "Old3 Ltd's account"). Money held for others ("client", "escrow", "trust") is not in it.
    static let ownAccountWords: Set<String> = ["s", "current", "cheque", "checking", "savings", "deposit", "business", "operating",
        "main", "currency", "foreign", "euro", "sterling", "dollar", "bank", "account", "accounts"]

    /// L4 — `long` is the holder `short` followed only by words naming one of its own accounts, with "account" among them
    /// ("oldcoft current account" of "oldcoft"): the holder's money, one party. The holder's name has a word of three or more
    /// letters; a group ("other connected companies") never.
    static func ownAccount(_ long: [String], of short: [String]) -> Bool {
        guard !short.isEmpty, long.count > short.count, Array(long.prefix(short.count)) == short,
              short.contains(where: { $0.count >= 3 && $0.contains(where: \.isLetter) }) else { return false }
        let tail = long.dropFirst(short.count)
        return tail.contains { $0 == "account" || $0 == "accounts" } && tail.allSatisfy(ownAccountWords.contains)
    }

    /// Accuracy D3b — a month with no day and no year in a money record's date ("June", "in June", "advance released in
    /// June"), or nil. Capitalised month words only (the verb "may" is no month).
    static func monthOnly(_ text: String?) -> VerifiedAnswerComposer.Day? {
        guard let text, !text.isEmpty else { return nil }
        return VerifiedAnswerComposer.completedMonths(quote: text, passage: "", documentDates: VerifiedAnswerComposer.DocumentDates(years: [0]))
            .first.map { VerifiedAnswerComposer.Day(year: nil, month: $0.month, day: nil) }
    }

    static let movementKinds: Set<String> = paidKinds.union(returnedKinds).union(["receipt", "fee"])
    /// Universality (2026-11-25): legal forms of any jurisdiction and titles are not part of a party's name key.
    /// Names with particles, honorifics and company suffixes (FAIR6 §9, 2026-11-26): the one list of `NameParts` (legal forms,
    /// honorifics, generational suffixes); "as", "se" and "cv" (also ordinary words or initials) only through NameParts' own
    /// reading of a name's end.
    static let legalSuffixes: Set<String> = NameParts.legalForms.union(NameParts.honorifics).union(NameParts.generational)
        .union(["the", "and"]).subtracting(["as", "se", "cv"])

    /// A written party name split into its name key tokens and account tails: "Pemberton Wholesale (Westpac ****6610)" →
    /// (["pemberton", "wholesale"], ["6610"]). Matching uses the money model's normalisation (CaseMoneyLedger.norm).
    static func partyKey(_ written: String) -> (tokens: [String], accounts: [String]) {
        let ns = written as NSString
        var accounts: [String] = []
        // Account tails: masked ("****2218", "XXXX0457"), an IBAN, or a 4+ digit number in brackets.
        if let re = try? NSRegularExpression(pattern: #"(?:[*xX•#]{2,}[\s-]?)+(\d{3,})|\b[A-Z]{2}\d{2}[A-Z0-9]{8,30}\b|\((?:[^()]*?\s)?(\d{4,})\)|(?i:ending(?:\s+in)?|a/c(?:\s+no\.?)?|acct\.?)\s*(\d{4,})"#) {
            for m in re.matches(in: written, range: NSRange(location: 0, length: ns.length)) {
                let r = (1..<m.numberOfRanges).lazy.map { m.range(at: $0) }.first { $0.location != NSNotFound } ?? m.range
                let t = ns.substring(with: r)
                let digits = String(t.filter(\.isNumber).suffix(4))
                if digits.count >= 3, !accounts.contains(digits) { accounts.append(digits) }
            }
        }
        // The name: before any bracket, letters and digits only; dotted initials join ("B.V." → "bv"); "M/s" (messrs) and
        // diacritics aside ("Müller" = "Muller").
        let base = (written.components(separatedBy: "(").first ?? written)
            .replacingOccurrences(of: #"(?i)(?<![\p{L}])m/s\.?\s+"#, with: "", options: .regularExpression)
            .folding(options: [.diacriticInsensitive, .widthInsensitive], locale: nil)
        let joined = base.replacingOccurrences(of: #"(?<=\b[A-Za-z])\.(?=[A-Za-z]\b)"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: ".", with: "")
        let tokens = CaseMoneyLedger.norm(joined).split(separator: " ").map(String.init).filter { !legalSuffixes.contains($0) }
        return (tokens, accounts)
    }

    /// Accuracy G1 — every token of the shorter name is a token of the longer one, or an initial of one ("B KERR" ⊂
    /// "BRADLEY J KERR"); at least two tokens, and one of them a whole word of three or more letters.
    /// Names with particles (FAIR6 §9): a particle is not the whole word that joins two names, and a surname's particles are
    /// part of it — "Juan Cueto" is not inside "Juan del Cueto", "Ahmed al Rashid" is not "Ahmed el Rashid".
    static func nameContained(_ a: [String], _ b: [String]) -> Bool {
        let (small, large) = a.count <= b.count ? (a, b) : (b, a)
        guard small.count >= 2 else { return false }
        var wholeWord = false
        for t in small {
            if large.contains(t) { if t.count >= 3 && !NameParts.particles.contains(t) { wholeWord = true }; continue }
            guard t.count == 1, large.contains(where: { $0.count > 1 && $0.hasPrefix(t) }) else { return false }
        }
        // The large name's particles before a word the small name shares must be the small name's too.
        for (i, t) in large.enumerated() where NameParts.particles.contains(t) && !small.contains(t) && i > 0 {
            guard let next = large[(i + 1)...].first(where: { !NameParts.particles.contains($0) }) else { continue }
            if small.contains(next) { return false }
        }
        return wholeWord
    }

    /// Accuracy E20 (FAIR10 intl5-barclays q1, 2026-11-30) — words that describe a GROUP of parties, not one party's name.
    static let groupWords: Set<String> = ["connected", "related", "associated", "affiliated", "other", "others", "various", "several",
        "companies", "company", "entities", "entity", "firms", "businesses", "accounts", "account", "recipients", "payees", "payers",
        "parties", "persons", "people", "individuals", "victims", "investors", "customers", "clients", "creditors", "members",
        "associates", "subsidiaries", "recipient", "payee", "party", "person", "individual", "victim", "investor", "customer",
        "client", "creditor", "member", "associate", "subsidiary", "family", "a", "an", "the", "of", "his", "her", "their", "its"]

    /// Accuracy E20 — a written name that is a group ("10 connected companies", "other connected companies", "various
    /// recipients", "Oldcoft Ltd and other connected companies"): its words are only group words and numbers, or it joins a
    /// name to "other …". A group is one party only with a name written exactly the same (or the AI's own "also written as");
    /// it never joins another name because they share words — "other connected companies" are by definition not the "10
    /// connected companies" that paid.
    static func isGroupName(_ written: String) -> Bool {
        let lower = written.lowercased()
        if lower.range(of: #"(?:^|\s)(?:and|&|plus)\s+(?:the\s+)?(?:other|various|several)\s"#, options: .regularExpression) != nil { return true }
        if lower.range(of: #"^\s*(?:the\s+)?(?:other|various|several)\s"#, options: .regularExpression) != nil { return true }
        let tokens = CaseMoneyLedger.norm(written).split(separator: " ").map(String.init)
        return !tokens.isEmpty && tokens.allSatisfy { groupWords.contains($0) || $0.allSatisfy(\.isNumber) }
    }

    /// Accuracy G1 — the reference the AI gave a money record ("…, ref VQ-REL-01 site services").
    static func reference(of r: CaseAIRecord) -> String? {
        guard let range = r.text.range(of: ", ref ", options: .backwards) else { return nil }
        let ref = r.text[range.upperBound...].trimmingCharacters(in: .whitespaces)
        return ref.isEmpty ? nil : ref
    }

    /// Accuracy G1 — two references name the same transfer: a shared code ("VQ-REL-01" in "VQ-REL-01 site services"), or
    /// the same words.
    static func sameReference(_ a: String?, _ b: String?) -> Bool {
        guard let a, let b else { return false }
        let ca = Set(VerifiedAnswerComposer.identifiers(in: a).map { $0.token.uppercased() })
        let cb = Set(VerifiedAnswerComposer.identifiers(in: b).map { $0.token.uppercased() })
        if !ca.isEmpty, !cb.isEmpty {
            if !ca.isDisjoint(with: cb) { return true }
            // Live run (2026-12-04, hard-harbor): the bank's "CN-01" and the ledger's "BMC-CN-01" are one credit note — a code
            // is the same as another written with a prefix ("<prefix>-<code>"), when the shorter code has a digit.
            return ca.contains { x in cb.contains { y in prefixed(x, y) || prefixed(y, x) } }
        }
        let na = CaseMoneyLedger.norm(a), nb = CaseMoneyLedger.norm(b)
        return !na.isEmpty && na == nb
    }

    /// `long` is `short` with a prefix: "BMC-CN-01" ends with "-CN-01". The short code must hold a digit and four characters.
    /// A prefix that makes a derived document (a credit note, reversal or refund: "CN-INV-0042", "REV-TX-1001") is never the
    /// same code as the original.
    static func prefixed(_ long: String, _ short: String) -> Bool {
        guard short.count >= 4, short.contains(where: \.isNumber), long.count > short.count, long.hasSuffix("-" + short) else { return false }
        let marker = long.dropLast(short.count + 1).split(separator: "-").last.map { $0.uppercased() } ?? ""
        return !["CN", "CR", "CRN", "DN", "R", "RV", "REV", "RF", "RFD", "REF", "RET"].contains(marker)
    }

    /// Review 2026-12-05 — a payee name that is a book account rather than a counterparty: an account number or an
    /// accounting word ("6420 Consulting fees", "VQ-ESCROW client account", "Suspense").
    static func bookAccount(_ name: String?) -> Bool {
        guard let name else { return false }
        if name.contains(where: \.isNumber) { return true }
        return name.range(of: #"(?i)\b(accounts?|a/c|fees?|expenses?|escrow|suspense|clearing|control|ledger|receivables?|payables?)\b"#,
                          options: .regularExpression) != nil
    }

    /// L4 (FAIR12-LIVE hard-harbor q1) — a book account named by an accounting word ("6420 Consulting fees", "Suspense"),
    /// never a party written with an account tail ("DEEPLINE ****7731").
    static func ledgerAccount(_ name: String?) -> Bool {
        guard let name else { return false }
        return name.range(of: #"(?i)\b(accounts?|a/c|fees?|expenses?|escrow|suspense|clearing|control|ledger|receivables?|payables?)\b"#,
                          options: .regularExpression) != nil
    }

    /// Accuracy D3 — the time of day a money record carries ("11:42" in its date or quote), or nil.
    static func timeOfDay(_ r: CaseAIRecord) -> String? {
        for t in [r.dateText ?? "", r.quote ?? ""] {
            if let m = t.range(of: #"(?<!\d)([01]?\d|2[0-3]):[0-5]\d(?!\d)"#, options: .regularExpression) { return String(t[m]) }
        }
        return nil
    }

    /// The most days a sender's debit and the receiver's credit of one referenced transfer may lie apart (also the briefing's
    /// discrepancy flag: two dates for one reference further apart than this are flagged, G2).
    static let settlementDays = 3
    /// Accuracy E15 (FAIR9 hard-harbor q1, 2026-11-29): the most days a LEDGER posting and the bank's clearing of one
    /// referenced payment may lie apart and still be ONE movement in a party's money (the 4 March posting of the 13 March
    /// wire, same reference BMC-0311, was counted as two receipts). The briefing still flags the two dates (G2): the money
    /// is counted once, the date difference is still shown.
    static let postingDays = 10

    /// Each party of the AI's money movements, one per real party: the same account tail, the same name (legal suffixes
    /// aside), one name's words all inside the other's (at least two words; an initial matches its word), or the AI's own
    /// "also written as" join them.
    /// Accuracy G1 (FAIR4 §5 item 3, 2026-11-25): movements are de-duplicated first — the same amount, a compatible currency,
    /// the same payer and payee, from different documents, on the same day (each document's own day/month order; both
    /// readings when a document's order is unknown) or with the same reference within `settlementDays` → one movement
    /// listing every document. An amount naming no currency takes its duplicates' currency, else the case's only currency.
    /// Sums are per currency: different currencies are never added or subtracted.
    public static func partyFlows(_ records: [CaseAIRecord]) -> [PartyFlow] {
        let money = records.filter { $0.kind == .fact && $0.entityType == CaseAIRecord.moneyType }
        let movements = money.filter { movementKinds.contains($0.role ?? "") }
        guard !movements.isEmpty else { return [] }
        // Every written name, in first-seen order.
        var written: [String] = []
        for r in movements { for n in [r.from, r.to].compactMap({ $0?.trimmingCharacters(in: .whitespaces) }) where !n.isEmpty && !written.contains(n) { written.append(n) } }
        // The AI's own spellings of one party.
        var aliasGroups: [Set<String>] = []
        for p in parties(records) { aliasGroups.append(Set(([p.name] + p.alsoWrittenAs).map { partyKey($0).tokens.joined(separator: " ") })) }
        var parent = Array(written.indices)
        func find(_ i: Int) -> Int { var i = i; while parent[i] != i { parent[i] = parent[parent[i]]; i = parent[i] }; return i }
        func union(_ a: Int, _ b: Int) { let x = find(a), y = find(b); if x != y { parent[max(x, y)] = min(x, y) } }
        let keys = written.map(partyKey)
        // Accuracy D3b (FAIR6 §6 item 4): an account label written as one word and a tail ("Larkfield ****3307") is the
        // party whose full name starts with that word ("LARKFIELD EDUCATIONAL SUPPLIES LTD") — only when exactly one full
        // name of the case starts with it and that one-word label is seen with exactly one account tail.
        // The name words without the account tail itself ("larkfield 3307" → "larkfield", "hdfc xxxx2201" → "hdfc").
        func words(_ k: (tokens: [String], accounts: [String])) -> [String] {
            k.tokens.filter { t in !k.accounts.contains { a in t.hasSuffix(a) && t.drop(while: { $0 == "x" }).allSatisfy(\.isNumber) } }
        }
        var fullNamesByFirst: [String: Set<String>] = [:]
        var tailsByWord: [String: Set<String>] = [:]
        for k in keys {
            let w = words(k)
            if w.count >= 2, let first = w.first { fullNamesByFirst[first, default: []].insert(w.joined(separator: " ")) }
            if w.count == 1, let only = w.first { tailsByWord[only, default: []].formUnion(k.accounts) }
        }
        func accountLabel(_ shortKey: (tokens: [String], accounts: [String]), of fullKey: (tokens: [String], accounts: [String])) -> Bool {
            let short = (tokens: words(shortKey), accounts: shortKey.accounts), full = (tokens: words(fullKey), accounts: fullKey.accounts)
            guard short.tokens.count == 1, let word = short.tokens.first, word.count >= 4, word.contains(where: \.isLetter), !short.accounts.isEmpty,
                  full.tokens.count >= 2, full.tokens.first == word,
                  (fullNamesByFirst[word] ?? []).count == 1, (tailsByWord[word] ?? []).count == 1 else { return false }
            return full.accounts.isEmpty || !Set(full.accounts).isDisjoint(with: short.accounts)
        }
        for i in written.indices {
            for j in written.indices where j > i {
                let a = keys[i], b = keys[j]
                let ta = a.tokens.joined(separator: " "), tb = b.tokens.joined(separator: " ")
                let sameAccount = !Set(a.accounts).isDisjoint(with: b.accounts)
                // One name written joined or split ("O'Brien" / "OBrien", "Al-Rashid" / "Al Rashid") is the same name.
                let sameName = !ta.isEmpty && (ta == tb || NameParts.compactEqual(a.tokens, b.tokens))
                let contained = nameContained(a.tokens, b.tokens)
                let aliased = aliasGroups.contains { $0.contains(ta) && $0.contains(tb) }
                // Two different account tails are two parties, whatever the names say.
                let differentAccounts = !a.accounts.isEmpty && !b.accounts.isEmpty && !sameAccount
                let labelled = accountLabel(a, of: b) || accountLabel(b, of: a)
                // Accuracy E20: a group name joins only an identical name or the AI's own alias, never by shared words.
                if isGroupName(written[i]) || isGroupName(written[j]) {
                    if !differentAccounts && (sameName || aliased) { union(i, j) }
                    continue
                }
                // L4: a holder's own account ("Oldcoft Ltd current account") is the holder ("Oldcoft Ltd").
                let owned = ownAccount(a.tokens, of: b.tokens) || ownAccount(b.tokens, of: a.tokens)
                if sameAccount || (!differentAccounts && (sameName || contained || aliased || labelled || owned)) { union(i, j) }
            }
        }
        var order: [Int] = []
        for i in written.indices where !order.contains(find(i)) { order.append(find(i)) }
        func root(_ name: String?) -> Int? {
            guard let n = name?.trimmingCharacters(in: .whitespaces), let i = written.firstIndex(of: n) else { return nil }
            return find(i)
        }
        func member(_ name: String?, of r: Int) -> Bool { root(name) == r }

        // Each document's day/month order, read from the dates its money records carry.
        var datesByDoc: [UUID: [String]] = [:]
        for r in money { if let d = r.document { datesByDoc[d, default: []].append([r.dateText, r.relation].compactMap { $0 }.joined(separator: " ")) } }
        let orderByDoc = datesByDoc.mapValues { DateOrder.dayFirst($0.joined(separator: "\n")) }

        // One entry per record, then clusters of the same movement.
        struct Entry {
            let record: CaseAIRecord; let value: Decimal; let currency: String?; let payer: Int?; let payee: Int?; let day: VerifiedAnswerComposer.Day?; let ref: String?
            /// Accuracy D3b — a date with a month and no day ("June 2026", "in June"), when the record has no full day.
            var month: VerifiedAnswerComposer.Day? = nil
        }
        let entries: [Entry] = movements.compactMap { r in
            guard let a = r.relation.flatMap(CaseAgent.amount) else { return nil }
            let cur = a.currency ?? (a.isCurrencyUnclear ? CaseAgent.unclearPrefix + (a.symbol ?? "?") : nil)
            let dates = VerifiedAnswerComposer.values(in: r.dateText ?? "").dates
            let day = dates.first(where: { $0.day != nil })
                .map { DateOrder.resolved($0, dayFirst: r.document.flatMap { orderByDoc[$0] ?? nil }) }
            var e = Entry(record: r, value: a.value < 0 ? -a.value : a.value, currency: cur, payer: root(r.from), payee: root(r.to), day: day, ref: reference(of: r))
            if day == nil { e.month = dates.first { $0.day == nil } ?? monthOnly(r.dateText) }
            return e
        }
        func hasCode(_ ref: String?) -> Bool { ref.map { !VerifiedAnswerComposer.identifiers(in: $0).isEmpty } ?? false }
        func codesContradict(_ a: Entry, _ b: Entry) -> Bool {
            guard let x = a.ref, let y = b.ref else { return false }
            return hasCode(x) && hasCode(y) && !sameReference(x, y)
        }
        func duplicate(_ a: Entry, _ b: Entry) -> Bool {
            guard a.value == b.value else { return false }
            if let x = a.currency, let y = b.currency, x != y { return false }
            // Accuracy E15 (FAIR9 hard-vantage q1, 2026-11-29): the same amount credited to the same payee on the same day in
            // two DIFFERENT documents is one transfer however the payer was named (a witness statement names the sender
            // loosely, the bank statement by its account; the payer may be unknown on one side).
            if let p = a.payee, p == b.payee, a.record.document != nil, !codesContradict(a, b) {
                if a.record.document != b.record.document, let x = a.day, let y = b.day, DateOrder.sameDay(x, y) { return true }
                // Accuracy E15 (FAIR9 intl5-barclays q1): two UNDATED records of one movement in ONE narrative document (a
                // release restating its figures in several sentences, the payer written each time a little differently:
                // "Oldcocdt Ltd", "Oldcocdt Ltd accounts"), neither carrying a reference code, are one restatement. A line with
                // a reference code ("CHQ-0002") is a ledger line and stays its own transaction (D3); prose references ("net
                // payments funded by overdrafts") are the sentence's wording, not a second payment.
                if a.record.document == b.record.document, a.day == nil, b.day == nil, a.month == nil, b.month == nil,
                   !hasCode(a.ref), !hasCode(b.ref) { return true }
            }
            guard a.payer == b.payer, a.payee == b.payee, a.payer != nil || a.payee != nil else { return false }
            if let x = a.day, let y = b.day, DateOrder.sameDay(x, y) { return true }
            guard sameReference(a.ref, b.ref) else { return false }
            guard let x = a.day, let y = b.day else { return true }
            return DateOrder.daysApart(x, y).map { $0 <= postingDays } ?? false
        }
        // Accuracy D3 (FAIR5 §6 item 3): within ONE document, two records of the same movement are one when they cite the same
        // line (the same quote, or one quote inside the other) or carry the same reference — the AI recording a statement line
        // from both parties' side. Two lines of one statement (different quotes and no shared reference), or a different
        // time of day, stay two transactions.
        func sameLine(_ a: Entry, _ b: Entry) -> Bool {
            let ta = timeOfDay(a.record), tb = timeOfDay(b.record)
            if let ta, let tb, ta != tb { return false }
            if let x = a.ref, let y = b.ref, !sameReference(x, y), !VerifiedAnswerComposer.identifiers(in: x).isEmpty,
               !VerifiedAnswerComposer.identifiers(in: y).isEmpty { return false }
            let qa = CaseMoneyLedger.norm(a.record.quote ?? ""), qb = CaseMoneyLedger.norm(b.record.quote ?? "")
            if qa.count >= 12, qb.count >= 12, qa == qb || qa.contains(qb) || qb.contains(qa) { return true }
            return sameReference(a.ref, b.ref) && !VerifiedAnswerComposer.identifiers(in: a.ref ?? "").isEmpty
        }
        // Accuracy E15: within one document, two undated records (no day, no month, no reference code) of the same movement
        // are one restatement.
        func bothUndated(_ a: Entry, _ b: Entry) -> Bool {
            a.day == nil && b.day == nil && a.month == nil && b.month == nil && !hasCode(a.ref) && !hasCode(b.ref)
        }
        // Accuracy E15 (FAIR9 hard-vantage q1): a record joins a cluster when it duplicates every DATED member (the anchors);
        // an undated member that joined by its reference alone ("VQ-REL-01 site services") must not keep a dated witness
        // record of the same day out. A cluster with no dated member keeps the all-members rule.
        // Accuracy E20 (FAIR10 hard-vantage q1, 2026-11-30): the sender's statement, the receiver's statement and a ledger date
        // one transfer differently (sent 01-10, credited 02/10). A record of ANOTHER document joins a dated cluster when it
        // shares a reference CODE with one member (VQ-TOP-01) and every other dated member could be the same movement: the same
        // amount, a compatible currency, the same payer and payee, no contradicting code, at most `settlementDays` apart. The
        // receiver's line with only bank wording ("SEPA credit transfer IN") no longer keeps the coded sender's line out.
        func couldBeSame(_ a: Entry, _ b: Entry) -> Bool {
            guard a.value == b.value, a.payer != nil, a.payee != nil, a.payer == b.payer, a.payee == b.payee else { return false }
            if let x = a.currency, let y = b.currency, x != y { return false }
            guard a.record.document != nil, a.record.document != b.record.document, !codesContradict(a, b) else { return false }
            guard let x = a.day, let y = b.day else { return false }
            return DateOrder.daysApart(x, y).map { $0 <= settlementDays } ?? false
        }
        // Live run (2026-12-04, hard-vantage q1 / hard-harbor q1): a ledger names its OWN account as the payee ("VQ-ESCROW client
        // account", "6420 Consulting fees") where the banks name the counterparty — one payment then counted twice. Two records
        // of different documents with the same payer, amount and currency, the same reference code, at most `settlementDays`
        // apart, are one movement whatever each calls the receiving account.
        func codedSame(_ a: Entry, _ b: Entry) -> Bool {
            guard a.value == b.value, hasCode(a.ref), hasCode(b.ref), sameReference(a.ref, b.ref) else { return false }
            // L4 (FAIR12-LIVE hard-harbor q1, 2026-12-07): the ledger may name its OWN expense account as the PAYER ("6420
            // Consulting fees → Bluewater", posted 2026-03-04) where the banks name the company (cleared 13 Mar): with the same
            // named payee, the same code and a book-account payer on one side it is the same payment, within the ledger's
            // posting window.
            let bookPayer = Self.ledgerAccount(a.record.from) != Self.ledgerAccount(b.record.from)
            if bookPayer {
                guard let p = a.payee, p == b.payee else { return false }
            } else {
                guard a.payer != nil, a.payer == b.payer else { return false }
                // Review 2026-12-05: two DIFFERENT named payees stay two payments (a batch payout to two investors under one
                // code) unless one of them is a book account ("6420 Consulting fees", "VQ-ESCROW client account").
                if let p = a.payee, let q = b.payee, p != q, !Self.bookAccount(a.record.to), !Self.bookAccount(b.record.to) { return false }
            }
            if let x = a.currency, let y = b.currency, x != y { return false }
            guard a.record.document != nil, a.record.document != b.record.document, let x = a.day, let y = b.day else { return false }
            return DateOrder.daysApart(x, y).map { $0 <= (bookPayer ? postingDays : settlementDays) } ?? false
        }
        func joinsByCode(_ anchors: [Entry], _ e: Entry) -> Bool {
            guard hasCode(e.ref), e.day != nil,
                  anchors.contains(where: { hasCode($0.ref) && sameReference($0.ref, e.ref)
                                            && (duplicate($0, e) || codedSame($0, e)) && $0.record.document != e.record.document })
            else { return false }
            return anchors.allSatisfy { duplicate($0, e) && $0.record.document != e.record.document || couldBeSame($0, e) || codedSame($0, e) }
        }
        var clusters: [[Entry]] = []
        for e in entries {
            if let i = clusters.firstIndex(where: { c in
                let anchors = c.filter { $0.day != nil }
                if !anchors.isEmpty, joinsByCode(anchors, e) { return true }
                return (anchors.isEmpty ? c : anchors).allSatisfy { duplicate($0, e) && ($0.record.document == nil || $0.record.document != e.record.document || sameLine($0, e) || bothUndated($0, e)) }
            }) { clusters[i].append(e) } else { clusters.append([e]) }
        }
        // Accuracy E20: the same join whatever order the records come in — two dated clusters of different documents are one
        // movement when one member of each joins by a shared reference code (or the same day) and every dated pair across them
        // could be the same movement.
        func joinable(_ x: [Entry], _ y: [Entry]) -> Bool {
            let ax = x.filter { $0.day != nil }, ay = y.filter { $0.day != nil }
            guard !ax.isEmpty, !ay.isEmpty, Set(x.compactMap(\.record.document)).isDisjoint(with: y.compactMap(\.record.document)) else { return false }
            let linked = ax.contains { a in ay.contains { b in
                codedSame(a, b) || duplicate(a, b) && ((hasCode(a.ref) && hasCode(b.ref) && sameReference(a.ref, b.ref)) || (a.day.flatMap { d in b.day.map { DateOrder.sameDay(d, $0) } } ?? false))
            } }
            return linked && ax.allSatisfy { a in ay.allSatisfy { b in duplicate(a, b) || couldBeSame(a, b) || codedSame(a, b) } }
        }
        var mergedAny = true
        while mergedAny {
            mergedAny = false
            outer: for i in clusters.indices {
                for j in clusters.indices where j > i && joinable(clusters[i], clusters[j]) {
                    clusters[i] += clusters[j]; clusters.remove(at: j); mergedAny = true; break outer
                }
            }
        }
        // Accuracy E24 (FAIR11 hard-vantage q1, 2026-12-01): the payer's bank dates a transfer the day it leaves (01-10, no
        // code) and the payee's bank the day it arrives (02-10, ref VQ-TOP-01) — one transfer counted twice made "kept"
        // figures false. Two dated clusters of different documents whose every pair could be the same movement (same
        // amount, parties and currency, within the settlement window, codes not contradicting) are one movement when each is
        // the OTHER's only such candidate in the case. Two or more candidates stay apart (they may be separate payments).
        func couldJoin(_ x: [Entry], _ y: [Entry]) -> Bool {
            // Deep-dive fix (2026-12-02): only a ONE-document record (the sender's bank or the receiver's) joins its other side;
            // a cluster that already holds two documents' records is a whole movement (joining it would swallow a second
            // payment of the same amount a day later).
            // Second review (2026-12-02): one exception — a side whose records of several documents all carry the SAME reference
            // code is one receipt booked twice (the receiver's bank and its ledger), and joins the other side's one-document
            // record (the payer's bank line, often without the code). Two documents' records without a shared code stay whole.
            func oneDocument(_ c: [Entry]) -> Bool { Set(c.compactMap(\.record.document)).count == 1 }
            func oneCodedReceipt(_ c: [Entry]) -> Bool {
                c.allSatisfy { hasCode($0.ref) } && c.allSatisfy { a in c.allSatisfy { b in sameReference(a.ref, b.ref) } }
            }
            guard (oneDocument(x) && (oneDocument(y) || oneCodedReceipt(y))) || (oneDocument(y) && oneCodedReceipt(x)) else { return false }
            let ax = x.filter { $0.day != nil }, ay = y.filter { $0.day != nil }
            guard !ax.isEmpty, !ay.isEmpty, Set(x.compactMap(\.record.document)).isDisjoint(with: y.compactMap(\.record.document)) else { return false }
            return ax.allSatisfy { a in ay.allSatisfy { b in couldBeSame(a, b) } }
        }
        mergedAny = true
        while mergedAny {
            mergedAny = false
            // Candidates share amount and parties (couldBeSame requires it): grouped once per pass, not every pair (big cases).
            var byKey: [String: [Int]] = [:]
            for k in clusters.indices {
                let e = clusters[k][0]
                byKey["\(e.value)|\(e.payer ?? -1)|\(e.payee ?? -1)", default: []].append(k)
            }
            func peers(_ k: Int) -> [Int] {
                let e = clusters[k][0]
                return byKey["\(e.value)|\(e.payer ?? -1)|\(e.payee ?? -1)"] ?? []
            }
            outer: for i in clusters.indices {
                let ci = peers(i).filter { $0 != i && couldJoin(clusters[i], clusters[$0]) }
                guard ci.count == 1, let j = ci.first else { continue }
                let cj = peers(j).filter { $0 != j && couldJoin(clusters[j], clusters[$0]) }
                guard cj == [i] else { continue }
                let (lo, hi) = (min(i, j), max(i, j))
                clusters[lo] += clusters[hi]; clusters.remove(at: hi); mergedAny = true; break outer
            }
        }
        // Accuracy D3b (FAIR6 §6 item 4): ACROSS documents, a movement recorded without a day (undated, or a month only) is
        // the ONE dated movement of the same amount, a compatible currency, the same payer and payee, whose references do not
        // contradict it (two different codes) and whose day falls in its month. Two or more such dated movements: kept apart,
        // and the undated one says it may be the same as them. Never within one document (two lines there are two
        // transactions, D3), and never two undated records of one document into one dated movement.
        func hasDay(_ c: [Entry]) -> Bool { c.contains { $0.day != nil } }
        func documents(_ c: [Entry]) -> Set<UUID> { Set(c.compactMap(\.record.document)) }
        func referencesContradict(_ a: [Entry], _ b: [Entry]) -> Bool {
            a.compactMap(\.ref).contains { x in b.compactMap(\.ref).contains { y in
                !VerifiedAnswerComposer.identifiers(in: x).isEmpty && !VerifiedAnswerComposer.identifiers(in: y).isEmpty && !sameReference(x, y)
            } }
        }
        func monthFits(_ undated: [Entry], _ dated: [Entry]) -> Bool {
            let days = dated.compactMap(\.day)
            return undated.compactMap(\.month).allSatisfy { m in
                days.contains { d in d.readings.contains { $0.month == m.month } && (m.year == nil || d.year == nil || m.year == d.year) }
            }
        }
        var absorbed = Set<Int>()
        var maybeSame: [Int: [Int]] = [:]
        for i in clusters.indices where !hasDay(clusters[i]) {
            let c = clusters[i], e = c[0], docs = documents(c)
            guard e.payer != nil, e.payee != nil, !docs.isEmpty else { continue }
            let candidates = clusters.indices.filter { j in
                guard j != i, !absorbed.contains(j), hasDay(clusters[j]) else { return false }
                let o = clusters[j][0]
                guard o.value == e.value, o.payer == e.payer, o.payee == e.payee else { return false }
                if let x = clusters[j].compactMap(\.currency).first, let y = c.compactMap(\.currency).first, x != y { return false }
                return documents(clusters[j]).isDisjoint(with: docs) && !referencesContradict(c, clusters[j]) && monthFits(c, clusters[j])
            }
            if candidates.count == 1, let j = candidates.first { clusters[j] += c; absorbed.insert(i) }
            else if candidates.count > 1 { maybeSame[i] = candidates }
        }
        var possible: [Int: [(date: String?, documents: [UUID])]] = [:]
        for (i, js) in maybeSame where !absorbed.contains(i) {
            possible[i] = js.map { j in (clusters[j].compactMap(\.day).first.map(DateOrder.show), Array(documents(clusters[j])).sorted { $0.uuidString < $1.uuidString }) }
        }
        let keptIndices = clusters.indices.filter { !absorbed.contains($0) }
        let possibleKept = keptIndices.map { possible[$0] ?? [] }
        clusters = keptIndices.map { clusters[$0] }
        // Currency: a cluster's named currency; else the one currency every named movement of the case uses.
        let clusterCurrency: [String?] = clusters.map { c in c.compactMap(\.currency).first }
        let named = Set(clusterCurrency.compactMap { $0 }.filter { !$0.hasPrefix(CaseAgent.unclearPrefix) })
        let unclearAny = clusterCurrency.contains { $0?.hasPrefix(CaseAgent.unclearPrefix) ?? false }
        // L4 (FAIR12-LIVE hard-harbor q1): no currency named anywhere and one unclear symbol ("$" — which dollar is not
        // said) for every movement that writes one: the amounts written bare are in that same unclear currency, so a
        // party's in and out are one sum ("$180,000 − $155,000"), not two buckets ("−155,000" and "$180,000").
        let unclearSymbols = Set(clusterCurrency.compactMap { $0 }.filter { $0.hasPrefix(CaseAgent.unclearPrefix) })
        let caseCurrency = named.count == 1 && !unclearAny ? named.first : (named.isEmpty && unclearSymbols.count == 1 ? unclearSymbols.first : nil)
        struct Cluster { var movement: Movement; let payer: Int?; let payee: Int? }
        var merged: [Cluster] = clusters.enumerated().map { i, c in
            let first = c[0]
            var docs: [UUID] = []
            for e in c { if let d = e.record.document, !docs.contains(d) { docs.append(d) } }
            let day = c.compactMap(\.day).first
            var m = Movement(value: first.value, currency: clusterCurrency[i] ?? caseCurrency ?? "", date: day.map(DateOrder.show),
                             reference: c.compactMap(\.ref).first, records: c.map(\.record.id), documents: docs)
            m.maybeSameAsDates = possibleKept[i].map { $0.date ?? "undated" }
            m.maybeSameAsDocuments = possibleKept[i].flatMap(\.documents)
            // Accuracy E15: an undated movement that may be one of several dated ones is listed but NOT counted.
            m.notCounted = !possibleKept[i].isEmpty
            // A bound only when no record of the movement writes the figure exactly.
            m.bound = c.allSatisfy { Self.isBoundAmount($0.record.relation) }
            // L4: the movement's payer is the one a record names as a party, not a ledger's own expense account.
            let payer = Self.ledgerAccount(first.record.from) ? (c.first { !Self.ledgerAccount($0.record.from) }?.payer ?? first.payer) : first.payer
            return Cluster(movement: m, payer: payer, payee: first.payee)
        }
        // Accuracy E20 (FAIR10 intl5-barclays q1, 2026-11-30): a narrative states a total and then itemises it ("payments of
        // more than £11.7 million were made from the account … Dylan received £1.675 million, more than £7.4 million went to
        // Old3, at least £1.545 million to other connected companies"). The total's counterparty is a group ("various
        // recipients"); two or more undated movements of the same party, the same direction, the same single document and
        // currency, to other counterparties, that together do not exceed it, are its parts: listed, not counted again.
        func groupRoot(_ r: Int?) -> Bool {
            // Deep-dive fix (2026-12-02): an unknown counterparty (a cash withdrawal with no payee) is not a group total.
            guard let r else { return false }
            return written.indices.filter { find($0) == r }.allSatisfy { isGroupName(written[$0]) }
        }
        for t in merged.indices where merged[t].movement.date == nil && !merged[t].movement.notCounted && merged[t].movement.documents.count == 1 {
            for outgoing in [true, false] {
                let own = outgoing ? merged[t].payer : merged[t].payee, other = outgoing ? merged[t].payee : merged[t].payer
                guard let own, groupRoot(other) else { continue }
                let total = merged[t].movement
                let parts = merged.indices.filter { j in
                    let m = merged[j].movement
                    return j != t && (outgoing ? merged[j].payer : merged[j].payee) == own
                        && (outgoing ? merged[j].payee : merged[j].payer) != other
                        && m.date == nil && !m.notCounted && m.documents == total.documents && m.currency == total.currency && m.value < total.value
                }
                let sum = parts.reduce(Decimal(0)) { $0 + merged[$1].movement.value }
                guard parts.count >= 2, sum <= total.value else { continue }
                for j in parts { merged[j].movement.notCounted = true; merged[j].movement.partOfTotal = total.term }
            }
        }
        // Accuracy E23 (FAIR11 mix6-bec q2, 2026-12-01): two documents each state "a total of" what one party paid another
        // ("a total of over $100 million" in the plea release, "a total of over $120,000,000" at sentencing). Those are two
        // statements of ONE total, not two payments: undated movements of the same payer, payee and currency, from different
        // documents, each recorded as a stated total, are listed and not added together.
        // Deep-dive fix (2026-12-02): only "a total of" in the document's own quote ("in total", "the total invoice", "totalling"
        // also describe ordinary single payments).
        let statedTotal = #"(?i)\ba\s+total\s+of\b"#
        let recordByID = Dictionary(movements.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        func isStatedTotal(_ m: Movement) -> Bool {
            m.records.contains { id in
                guard let r = recordByID[id] else { return false }
                return r.quote.map { $0.range(of: statedTotal, options: .regularExpression) != nil } ?? false
            }
        }
        let totalCandidates = merged.indices.filter { i in
            let m = merged[i].movement
            return m.date == nil && !m.notCounted && merged[i].payer != nil && merged[i].payee != nil && isStatedTotal(m)
        }
        for i in totalCandidates where !merged[i].movement.notCounted {
            let same = totalCandidates.filter { j in
                merged[j].payer == merged[i].payer && merged[j].payee == merged[i].payee && merged[j].movement.currency == merged[i].movement.currency
            }
            guard same.count >= 2 else { continue }
            // Each from its own documents: one document listing two totals is two transactions (D3), never merged here.
            let docSets = same.map { Set(merged[$0].movement.documents) }
            guard docSets.indices.allSatisfy({ a in docSets.indices.allSatisfy { b in a == b || docSets[a].isDisjoint(with: docSets[b]) } }) else { continue }
            // The same figure stated in two documents is one total: counted once (the first), the others listed. Differing
            // figures: none counted (the documents disagree; the AI and the person decide).
            if Set(same.map { merged[$0].movement.value }).count == 1 {
                for j in same.dropFirst() { merged[j].movement.notCounted = true; merged[j].movement.restatedTotal = true }
            } else {
                for j in same { merged[j].movement.notCounted = true; merged[j].movement.restatedTotal = true }
            }
        }

        func totals(_ ms: [Movement]) -> [String: Decimal] {
            var t: [String: Decimal] = [:]
            for m in ms where !m.notCounted { t[m.currency, default: 0] += m.value }
            return t
        }
        func expression(_ all: [Movement]) -> String? {
            let ms = all.filter { !$0.notCounted }
            guard !ms.isEmpty else { return nil }
            let byCurrency = Dictionary(grouping: ms, by: \.currency)
            return byCurrency.keys.sorted().compactMap { cur in
                CaseAgent.sum(plus: (byCurrency[cur] ?? []).map(\.term), minus: [])?.expression
            }.joined(separator: "; ")
        }
        return order.map { r in
            let names = written.indices.filter { find($0) == r }.map { written[$0] }
            // A movement inside one party (payer and payee the same) is neither in nor out.
            let incoming = merged.filter { $0.payee == r && $0.payer != r }.map(\.movement)
            let outgoing = merged.filter { $0.payer == r && $0.payee != r }.map(\.movement)
            let inT = totals(incoming), outT = totals(outgoing)
            var keptT: [String: Decimal] = [:]
            var keptText: String?
            if !incoming.isEmpty && !outgoing.isEmpty {
                // L4: a currency with a counted figure written as a bound ("more than £13.9 million") has no exact kept figure.
                let boundCurrencies = Set((incoming + outgoing).filter { !$0.notCounted && $0.bound }.map(\.currency))
                let currencies = Set(inT.keys).union(outT.keys)
                for cur in currencies where !boundCurrencies.contains(cur) { keptT[cur] = (inT[cur] ?? 0) - (outT[cur] ?? 0) }
                keptText = currencies.sorted().map { cur in
                    let c: String? = cur.isEmpty ? nil : cur
                    let difference = CaseAgent.format(inT[cur] ?? 0, c) + " − " + CaseAgent.format(outT[cur] ?? 0, c)
                    guard let k = keptT[cur] else { return difference + " — not an exact figure: an amount is written as a bound (\"more than\", \"at least\", \"about\")" }
                    return difference + " = " + CaseAgent.format(k, c)
                }.joined(separator: "; ")
            }
            let balanceRecords = money.filter { $0.role == "balance" && (member($0.to, of: r) || ($0.to == nil && member($0.from, of: r))) }
            let balances = balanceRecords.map { b -> String in
                let t = b.text.lowercased()
                let label = t.contains("opening") ? " (opening balance)" : t.contains("closing") ? " (closing balance)" : " (balance)"
                return "\(b.dateText ?? "undated") \(b.relation ?? "")\(label)"
            }
            var recordIDs: [UUID] = (incoming + outgoing).flatMap(\.records)
            recordIDs += balanceRecords.map(\.id)
            var accounts: [String] = []
            for n in names { for a in partyKey(n).accounts where !accounts.contains(a) { accounts.append(a) } }
            var docs: [UUID] = []
            for d in (incoming + outgoing).flatMap(\.documents) + balanceRecords.compactMap(\.document) where !docs.contains(d) { docs.append(d) }
            var flow = PartyFlow(name: names[0], names: names, accounts: accounts, moneyIn: expression(incoming), moneyOut: expression(outgoing),
                                 kept: keptText, keptTotals: keptT, inTotals: inT, outTotals: outT, balances: balances,
                                 records: recordIDs, documents: docs)
            flow.incoming = incoming; flow.outgoing = outgoing
            return flow
        }
    }

    /// One party's line, for the briefing and the question task: "Ardmore Project Services Ltd (also written …): kept (in −
    /// out) EUR 600,000 − EUR 550,000 = EUR 50,000; money in EUR 600,000 (2026-09-03, recorded in [D2] [D3] [D5]); …".
    /// Accuracy G1: each movement once, with every document that records it; one column per currency.
    public static func flowLine(_ f: PartyFlow, number: [UUID: Int]) -> String {
        var head = f.name
        let others = f.names.dropFirst()
        if !others.isEmpty { head += " (also written: " + others.prefix(3).joined(separator: "; ") + ")" }
        func docTags(_ ids: [UUID]) -> String {
            Array(Set(ids.compactMap { number[$0] })).sorted().map { "[D\($0)]" }.joined(separator: " ")
        }
        func list(_ ms: [Movement]) -> String {
            guard !ms.isEmpty else { return "none recorded" }
            let byCurrency = Dictionary(grouping: ms, by: \.currency)
            return byCurrency.keys.sorted().map { cur in
                let items = byCurrency[cur] ?? []
                func term(_ m: Movement) -> String {
                    let tags = docTags(m.documents)
                    // Accuracy D3b / E15: an undated movement that may be one of several dated ones is said so and not counted.
                    let maybe = m.maybeSameAsDates.isEmpty ? nil : "may be the same as the movement dated " + m.maybeSameAsDates.joined(separator: " or ")
                        + (docTags(m.maybeSameAsDocuments).isEmpty ? "" : " " + docTags(m.maybeSameAsDocuments))
                    let part = m.partOfTotal.map { "part of the stated total " + $0 }
                    let restated = m.restatedTotal ? "a stated total — the documents state this total differently, never added together" : nil
                    let detail = [m.date, tags.isEmpty ? nil : (m.documents.count > 1 ? "recorded in " + tags : tags), maybe, part, restated].compactMap { $0 }.joined(separator: ", ")
                    return m.term + (detail.isEmpty ? "" : " (\(detail))")
                }
                let counted = items.filter { !$0.notCounted }, doubtful = items.filter(\.notCounted)
                let total = CaseAgent.format(counted.reduce(Decimal(0)) { $0 + $1.value }, cur.isEmpty ? nil : cur)
                var s = counted.isEmpty ? "" : counted.map(term).joined(separator: " + ") + (counted.count > 1 ? " = " + total : "")
                if !doubtful.isEmpty { s += (s.isEmpty ? "" : "; ") + "not counted: " + doubtful.map(term).joined(separator: ", ") }
                return s
            }.joined(separator: "; ")
        }
        var parts: [String] = []
        // Kept first (the line may be shortened for length; the per-party result must survive).
        if let kept = f.kept {
            let currencies = Set(f.inTotals.keys).union(f.outTotals.keys)
            parts.append(currencies.count <= 1 ? "kept (in − out) " + kept : "kept (in − out, per currency) " + kept + " (currencies never added together)")
        }
        parts.append("money in " + list(f.incoming))
        parts.append("money out " + list(f.outgoing))
        if !f.balances.isEmpty { parts.append("balances quoted: " + f.balances.joined(separator: ", ")) }
        let tags = docTags(f.documents)
        return "- \(head): " + parts.joined(separator: "; ") + (tags.isEmpty ? "" : " " + tags)
    }

    /// Accuracy F2 — a question that asks where money went, to trace it, or what was kept or net.
    public static func asksMoneyTrace(_ question: String) -> Bool {
        let q = question.lowercased()
        let cues = ["trace", "where did", "where has", "where have", "where was", "where the money", "where it went", "go?", "net", "kept",
                    "keep", "retain", "end up", "ended up", "round trip", "round-trip", "flow", "came back", "come back"]
        return cues.contains { cue in
            q.range(of: #"(?<![a-z])"# + NSRegularExpression.escapedPattern(for: cue) + (cue.hasSuffix("?") ? "" : #"(?![a-z])"#),
                    options: .regularExpression) != nil
        }
    }

    /// Accuracy F2 — for a trace / where-did-it-go / net / kept question, the money lines of the parties it names (any of
    /// their written names, by name tokens), else of every party that both received and paid out (at most 10). Empty for
    /// any other question. Question-specific: goes in the question task, never in the stable prefix.
    public static func questionMoneyLines(_ question: String, records: [CaseAIRecord], number: [UUID: Int]) -> [String] {
        guard asksMoneyTrace(question) else { return [] }
        let flows = partyFlows(records)
        guard !flows.isEmpty else { return [] }
        let qTokens = Set(VerifiedAnswerComposer.nameTokens(question))
        let named = flows.filter { f in
            f.names.contains { n in
                let t = partyKey(n).tokens.filter { $0.count > 2 }
                return !t.isEmpty && t.allSatisfy(qTokens.contains)
            } || f.names.contains { n in
                // A distinctive first word of the name ("Pemberton", "Bluewater") is enough.
                guard let first = partyKey(n).tokens.first, first.count >= 5 else { return false }
                return qTokens.contains(first)
            }
        }
        var chosen = named
        for f in flows where f.isIntermediary && !chosen.contains(f) { chosen.append(f) }
        return chosen.prefix(10).map { flowLine($0, number: number) }
    }

    /// The AI's classification for a money record of the case's money ledger: the AI money record citing the same document
    /// with the same amount (exactly, as the app reads it). nil: the AI recorded no such amount there (the record stays
    /// unclassified — a candidate — until the AI or a person classifies it).
    /// The AI's kind for one bank-statement row. A statement's rows share amounts (two debits and a credit of 50,000), so the
    /// amount alone never decides: a row with a reference matches only an AI money record of the same document whose quote or
    /// text names that reference (its last word, "KS-78410" of "UTR KS-78410"); a row without one matches by its day, or by its
    /// amount only when the document holds exactly one AI money record of that amount. Investigator's run 2026-12-16.
    public static func classification(statementRowReference reference: String?, date: String?, amount: String, document: UUID?,
                                      in records: [CaseAIRecord]) -> String? {
        guard let a = CaseAgent.amount(amount) else { return nil }
        let money = records.filter { r in
            guard r.kind == .fact, r.entityType == CaseAIRecord.moneyType, document == nil || r.document == document,
                  let b = r.relation.flatMap(CaseAgent.amount) else { return false }
            return b.value == a.value && (a.currency == nil || b.currency == nil || a.currency == b.currency)
        }
        guard !money.isEmpty else { return nil }
        func names(_ r: CaseAIRecord, _ needle: String) -> Bool {
            ((r.quote ?? "") + " " + r.text + " " + (r.quoteB ?? "")).localizedCaseInsensitiveContains(needle)
        }
        if let reference = reference?.trimmingCharacters(in: .whitespacesAndNewlines), !reference.isEmpty {
            let token = reference.split(whereSeparator: { $0 == " " }).last.map(String.init) ?? reference
            return money.first { names($0, token) }?.role
        }
        if let date, !date.isEmpty, let hit = money.first(where: { names($0, date) || ($0.dateText ?? "").contains(date) }) { return hit.role }
        return money.count == 1 ? money[0].role : nil
    }

    /// D8 (nine-persona run 2026-12-19): a statement's refund credit of 118,000 was classified "payment (money out)" — the
    /// document held three AI money records of 118,000 (two payments and the refund) and the first one won. Several AI
    /// records of the same amount in one document now decide only through the record's own quote (the AI record whose quote
    /// is the same passage, or contains it, or is contained by it); when they still disagree the record stays unclassified.
    public static func classification(amount: String, document: UUID?, quote: String? = nil, in records: [CaseAIRecord]) -> String? {
        guard let a = CaseAgent.amount(amount) else { return nil }
        let money = records.filter { r in
            guard r.kind == .fact, r.entityType == CaseAIRecord.moneyType, r.document == document || document == nil,
                  let b = r.relation.flatMap(CaseAgent.amount) else { return false }
            return b.value == a.value && (a.currency == nil || b.currency == nil || a.currency == b.currency)
        }
        func agreed(_ rs: [CaseAIRecord]) -> String? {
            let roles = Set(rs.compactMap(\.role))
            return roles.count == 1 ? roles.first : nil
        }
        if let role = agreed(money) { return role }
        guard money.count > 1, let q = quote.map(key), !q.isEmpty else { return nil }
        let same = money.filter { r in
            let k = key(r.quote ?? "")
            return !k.isEmpty && (k == q || k.contains(q) || q.contains(k))
        }
        return agreed(same)
    }

    // MARK: - Merge decisions (the app proposes, the AI decides)

    public enum MergeDecision: String, Sendable, Equatable {
        /// The AI recorded both spellings as one person or organisation.
        case same
        /// The AI recorded both as separate people or organisations, neither naming the other.
        case different
        /// The AI has not said: nothing is merged.
        case undecided
    }

    /// The AI's decision on one alias candidate the app proposed (a lone spelling and a corroborated one).
    public static func mergeDecision(_ a: String, _ b: String, records: [CaseAIRecord]) -> MergeDecision {
        let ka = key(a), kb = key(b)
        guard ka != kb else { return .same }
        let all = parties(records)
        if all.contains(where: { p in
            let names = Set([p.key] + p.alsoWrittenAs.map(key))
            return names.contains(ka) && names.contains(kb)
        }) { return .same }
        let hasA = all.contains { $0.key == ka || $0.alsoWrittenAs.map(key).contains(ka) }
        let hasB = all.contains { $0.key == kb || $0.alsoWrittenAs.map(key).contains(kb) }
        return hasA && hasB ? .different : .undecided
    }

    // MARK: - Causal language (the AI judges)

    /// Whether a source states the cause, as the AI judged it: the AI's quote-checked relationship or fact records whose
    /// quote is in the evidence and whose relation or text says it caused, led to or resulted in something. nil: the AI has
    /// not judged it (the causal-marker rule is then only a hint).
    public static func sourceStatesCause(claim: String, evidenceTexts: [String], records: [CaseAIRecord]) -> Bool? {
        let evidence = evidenceTexts.map(key)
        let judged = records.filter { r in
            guard let q = r.quote, !q.isEmpty else { return false }
            let kq = key(q)
            return evidence.contains { $0.contains(kq) }
        }
        guard !judged.isEmpty else { return nil }
        let causal = ["caused", "cause", "led to", "resulted in", "because", "due to"]
        return judged.contains { r in
            let said = ((r.relation ?? "") + " " + r.text).lowercased()
            return causal.contains { said.contains($0) }
        }
    }
}

// MARK: - Accuracy G2: each document's own day/month order

/// Accuracy G2 (FAIR4 §5 item 4, 2026-11-25) — a numeric date such as "03/09/2026" is read in its document's own order:
/// day-first when the document writes a day over 12 first ("13/03/2026", "30/09/2026") or day-month words ("13 Mar",
/// "08 Jul 26"), or — with no date evidence — names a non-US currency or bank format (€, £, ₹, EUR, GBP, INR, AUD, IBAN,
/// BSB …); month-first only when the document writes a month first that cannot be a day ("09/30/2026") or month-day words
/// ("March 13, 2026"), or with no date evidence is US-styled (USD, "U.S."). Unknown: both readings are kept (`Day.readings`).
public nonisolated enum DateOrder {
    typealias Day = VerifiedAnswerComposer.Day

    /// true = day-first, false = month-first, nil = cannot tell.
    public static func dayFirst(_ text: String) -> Bool? {
        func count(_ pattern: String, in text: String = text, _ test: ([String]) -> Bool) -> Int {
            guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return 0 }
            let ns = text as NSString
            return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).filter { m in
                test((0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) })
            }.count
        }
        let numeric = #"(?<![\d.])(\d{1,2})[/.-](\d{1,2})[/.-](\d{4}|\d{2})(?![\d])"#
        let dayFirstNumeric = count(numeric) { g in (Int(g[1]) ?? 0) > 12 && (1...12).contains(Int(g[2]) ?? 0) }
        let monthFirstNumeric = count(numeric) { g in (Int(g[2]) ?? 0) > 12 && (1...12).contains(Int(g[1]) ?? 0) }
        if dayFirstNumeric > 0 && monthFirstNumeric == 0 { return true }
        if monthFirstNumeric > 0 && dayFirstNumeric == 0 { return false }
        if dayFirstNumeric > 0 && monthFirstNumeric > 0 { return nil }
        let month = VerifiedAnswerComposer.monthAlternation
        let dayWordPattern = #"\b\d{1,2}(?:st|nd|rd|th)?\s+(?:of\s+)?"# + month + #"(?:,?\s*\d{4}\b|\s+\d{2}\b)?"#
        let dayWord = count(dayWordPattern) { _ in true }
        // "08 Jul 26" is day-month-year, never "Jul 26": month-day words are read with the day-month ones taken out.
        let rest = text.replacingOccurrences(of: dayWordPattern, with: " ", options: [.regularExpression, .caseInsensitive])
        let wordDay = count(#"\b"# + month + #"\s+\d{1,2}(?:st|nd|rd|th)?\b(?![,.]?\d{3})"#, in: rest) { _ in true }
        if dayWord > wordDay { return true }
        if wordDay > dayWord { return false }
        // No date evidence: the document's currency or bank format.
        // Universality: the currencies and bank formats of day-first countries (most of the world).
        let nonUS = #"[€£₹₨₽₺₦₱₪৳]|\b(?:EUR|GBP|INR|AUD|NZD|SGD|HKD|ZAR|CHF|AED|SAR|QAR|KWD|OMR|BHD|PKR|LKR|BDT|NPR|MYR|IDR|THB|VND|PHP|NGN|KES|EGP|TRY|RUB|BRL|ARS|CLP|COP|MXN|PLN|CZK|HUF|SEK|NOK|DKK|ILS|IBAN|BSB|SEPA|IFSC|NEFT|RTGS|IMPS|UPI|Rs\.?)\b"#
        let us = #"\bUSD\b|\bU\.S\.|\bUS\$"#
        let n = text.range(of: nonUS, options: .regularExpression) != nil, u = text.range(of: us, options: .regularExpression) != nil
        if n && !u { return true }
        if u && !n { return false }
        return nil
    }

    /// The date in its document's order: a swappable date is fixed when the order is known.
    static func resolved(_ d: Day, dayFirst: Bool?) -> Day {
        guard d.swappable, let day = d.day, let df = dayFirst else { return d }
        return df ? Day(year: d.year, month: day, day: d.month) : Day(year: d.year, month: d.month, day: day)
    }

    /// The same day under some reading of each (a missing year matches any year).
    static func sameDay(_ a: Day, _ b: Day) -> Bool {
        a.readings.contains { x in b.readings.contains { y in x.month == y.month && x.day == y.day } } && (a.year == nil || b.year == nil || a.year == b.year)
    }

    /// The fewest days between some reading of each (nil when a day is missing).
    static func daysApart(_ a: Day, _ b: Day) -> Int? {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC") ?? .current
        var best: Int?
        for x in a.readings { for y in b.readings {
            guard let dx = x.day, let dy = y.day,
                  let da = cal.date(from: DateComponents(year: a.year ?? b.year ?? 2000, month: x.month, day: dx)),
                  let db = cal.date(from: DateComponents(year: b.year ?? a.year ?? 2000, month: y.month, day: dy)),
                  let n = cal.dateComponents([.day], from: da, to: db).day else { continue }
            best = min(best ?? Int.max, abs(n))
        } }
        return best
    }

    /// "2026-09-03"; an unresolved swappable date shows both readings ("2026-03-09 or 2026-09-03").
    static func show(_ d: Day) -> String {
        func one(_ m: Int, _ day: Int?) -> String {
            let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
            guard let y = d.year else { return "\(day.map(String.init) ?? "") \(months[max(0, min(11, m - 1))]) (no year)" }
            return String(format: "%04ld-%02ld-%02ld", y, m, day ?? 1)
        }
        return d.readings.map { one($0.month, $0.day) }.joined(separator: " or ")
    }
}
