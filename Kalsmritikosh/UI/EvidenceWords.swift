//
//  EvidenceWords.swift
//  Kalsmritikosh
//
//  Persona walk 2026-12-07 (owner: "is it look like any persona daily environment they used to work?"). The Evidence area
//  is the whole library — every document added, before any case. These are the words it uses for the chosen persona: what
//  they call the papers they add, the heading of each tab, and where their per-case work (exhibit numbers, privilege,
//  custody, statements by account and period, which record proves which step) is kept. The records are the same for
//  everyone; only the words change. Pure, so the words are tested without a window.
//

import Foundation

public nonisolated struct EvidenceWords: Sendable, Equatable {
    /// One item / several, in the persona's word ("document", "record", "paper").
    public let item: String
    public let items: String
    /// The Sources tab's heading and the line under it.
    public let sourcesHeading: String
    public let sourcesLead: String
    /// Where the per-case work on these documents is kept (one sentence, naming the case's Evidence tab).
    public let caseWork: String
    /// The Subjects (topics) tab's line under its heading.
    public let subjectsLead: String
    /// Their word for a case.
    public let caseWord: String

    /// "1 document", "3 records".
    public func count(_ n: Int) -> String { "\(n.formatted()) \(n == 1 ? item : items)" }
    /// "Documents", "Records".
    public var itemsTitle: String { items.prefix(1).uppercased() + items.dropFirst() }

    /// The words for the persona chosen in Your work (nil: none chosen yet).
    public static func current(_ d: UserDefaults = AppDefaults.store) -> EvidenceWords { .for(WorkProfile.persona(d)) }

    public static func `for`(_ persona: WorkPersona?) -> EvidenceWords {
        let word = persona?.caseWord ?? "case"
        switch persona {
        case .lawyer?:
            return EvidenceWords(item: "document", items: "documents", sourcesHeading: "Documents for your matters",
                                 sourcesLead: "Disclosure, correspondence, pleadings and the client's papers — read where they are, never moved or changed.",
                                 caseWork: "Exhibit numbers, privilege review and the production set with Bates numbers are kept per matter: open the matter ▸ Evidence.",
                                 subjectsLead: "Subjects that recur across your documents — parties, contracts, events. Choose one to read its story with the pages behind it.",
                                 caseWord: word)
        case .forensicAccountant?:
            return EvidenceWords(item: "record", items: "records", sourcesHeading: "Statements, ledgers and records",  // jargon-ok: the accountant's own word (their client's ledgers), not the app's ledger
                                 sourcesLead: "Bank statements, ledgers, invoices and the papers around them — read where they are, never moved or changed.",  // jargon-ok: the accountant's own word (their client's ledgers), not the app's ledger
                                 caseWork: "Statements are imported per engagement, by account and period, and every figure keeps the page it comes from: open the engagement ▸ Evidence.",
                                 subjectsLead: "Subjects that recur across your records — counterparties, accounts, payments. Choose one to read its story with the pages behind it.",
                                 caseWord: word)
        case .journalist?, .contentCreator?:
            return EvidenceWords(item: "source document", items: "source documents", sourcesHeading: "Source documents",
                                 sourcesLead: "Documents, emails, recordings and notes behind your stories — each one dated, each line traceable to it.",
                                 caseWork: "Which source backs each claim, and the right of reply, are kept per \(word): open the \(word) ▸ Evidence.",
                                 subjectsLead: "Subjects that recur across your sources — people, organisations, events. Choose one to read who said what, with the source behind each line.",
                                 caseWord: word)
        case .researcher?:
            return EvidenceWords(item: "source", items: "sources", sourcesHeading: "Papers, data and notes",
                                 sourcesLead: "Papers, data files, transcripts and field notes — read where they are, every quote traceable to its page.",
                                 caseWork: "Which source supports each finding is kept per project: open the project ▸ Evidence.",
                                 subjectsLead: "Subjects that recur across your sources — themes, people, places. Choose one to read what the sources say, with the page behind each line.",
                                 caseWord: word)
        case .genealogist?:
            return EvidenceWords(item: "record", items: "records", sourcesHeading: "Records",
                                 sourcesLead: "Certificates, census returns, parish registers, letters and photographs — read where they are, never moved or changed.",
                                 caseWork: "Which record proves each step, and the exhibit numbers for a proof argument, are kept per research case: open the research case ▸ Evidence.",
                                 subjectsLead: "People, families and places that recur across your records. Choose one to read what the records say, with the record behind each line.",
                                 caseWord: word)
        case .individual?:
            return EvidenceWords(item: "paper", items: "papers", sourcesHeading: "My papers",
                                 sourcesLead: "Letters, emails, contracts, receipts and photos about your matter — read where they are on your Mac, never moved or changed.",
                                 caseWork: "The papers for one dispute are put in order in its file: open your file ▸ Evidence.",
                                 subjectsLead: "Subjects that come up across your papers — people, companies, payments. Choose one to read what happened, with the paper behind each line.",
                                 caseWord: word)
        case .siu?:
            return EvidenceWords(item: "document", items: "documents", sourcesHeading: "Claim documents",
                                 sourcesLead: "Claim forms, policies, invoices, photographs and recorded statements — read where they are, never moved or changed.",
                                 caseWork: "Exhibit numbers and the custody record are kept per claim: open the claim ▸ Evidence.",
                                 subjectsLead: "Subjects that recur across your claim documents — people, vehicles, addresses, payments. Choose one to read its story with the pages behind it.",
                                 caseWord: word)
        case .compliance?:
            return EvidenceWords(item: "evidence item", items: "evidence items", sourcesHeading: "Evidence items",
                                 sourcesLead: "Complaints, emails, policies, records and interview notes — read where they are, never moved or changed.",
                                 caseWork: "Exhibit numbers and the case log are kept per case: open the case ▸ Evidence.",
                                 subjectsLead: "Subjects that recur across your evidence — people, teams, incidents. Choose one to read its story with the pages behind it.",
                                 caseWord: word)
        case .investigator?, nil:
            return EvidenceWords(item: "evidence item", items: "evidence items", sourcesHeading: "Evidence items",
                                 sourcesLead: "Documents, emails, statements, photographs and recordings — read where they are, never moved or changed.",
                                 caseWork: "Exhibit numbers and the custody record are kept per case: open the case ▸ Evidence.",
                                 subjectsLead: "Subjects that recur across your evidence — people, organisations, events. Choose one to read its story with the pages behind it.",
                                 caseWord: word)
        }
    }

    /// Words of the reading engine that an everyday Evidence screen never shows; they belong in Technical details.
    public static let engineWords: [String] = [
        "chunk", "causal", "counterfactual", "embedding", "embedded", "vector", "llm", "in flight", "knowledgeobject",
        "pipeline", "throughput", "stub", "loader", "self-check", "entities", "ocr",
    ]

    /// The engine words in `text` (lower-cased match), for the tests that keep everyday screens plain.
    public static func engineWordsIn(_ text: String) -> [String] {
        let t = text.lowercased()
        return engineWords.filter { t.contains($0) }
    }
}

/// What the everyday Reading progress tab says: how many were read, how many are still being read, how many could not be
/// read, and the one next step. Pure, so every state is tested.
public nonisolated struct ReadingProgressSummary: Sendable, Equatable {
    public enum Next: Sendable, Equatable { case addFolder, seeUnread, keepWorking, openCases }
    public let headline: String
    public let detail: String
    public let next: Next
    public let nextLabel: String

    /// The calm line shown when an internal check failed (the check itself is in Technical details).
    public static let maintenanceLine = "A maintenance check found something to tidy. Your documents and your work are not affected — Technical details… shows what it was."

    /// - Parameters: read — items read; reading — still being read; unread — could not be read; preparing — still being
    ///   prepared for questions asked in your own words (searches by word already work).
    public static func make(read: Int, reading: Int, unread: Int, preparing: Bool, words w: EvidenceWords) -> ReadingProgressSummary {
        let total = read + reading + unread
        if total == 0 {
            return .init(headline: "Nothing added yet",
                         detail: "Add the folder that holds your \(w.items). Files are read where they are; nothing is moved or copied.",
                         next: .addFolder, nextLabel: "Add a folder in Sources")
        }
        if reading > 0 {
            return .init(headline: "Reading — \(read.formatted()) of \(total.formatted()) \(total == 1 ? w.item : w.items) read so far",
                         detail: "You can start work now: what is already read can be searched and asked about. The rest is added as it is read.",
                         next: .keepWorking, nextLabel: "Open Cases")
        }
        if unread > 0 {
            return .init(headline: "\(w.count(read).capitalizedFirst) read · \(unread.formatted()) could not be read",
                         detail: "Each one that could not be read is listed in Sources with the reason — a password, a damaged file, or a scan without text — and a button to read it again.",
                         next: .seeUnread, nextLabel: "See which ones in Sources")
        }
        let tail = preparing ? " Still preparing them for questions in your own words; searching by word already works." : ""
        return .init(headline: "All \(w.count(read)) read",
                     detail: "Everything you added has been read." + tail,
                     next: .openCases, nextLabel: "Open Cases")
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
