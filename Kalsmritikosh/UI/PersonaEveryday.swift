//
//  PersonaEveryday.swift
//  Kalsmritikosh
//
//  Persona walk 2026-12-07 (owner: "think yourself as each persona … is it look like any persona daily environment they
//  used to work?"). The words Search, Ask, Settings, Help, Everything else and Professional Jobs use for each profession:
//  what they type into a search on an ordinary day (a name, a date, an amount, a claim, a record), the questions they ask,
//  and the screens they open most. Presentation only: the same search runs and the same answer is given whoever asks; only
//  the examples and the order of the tools change. With no persona chosen the investigator's words are used, as everywhere
//  else. The case word and the list's names come from ShellWords; engine words are kept out (EvidenceWords.engineWordsIn).
//

import SwiftUI

/// One example search in the person's words, with the case-search text that runs it and the plain words the library
/// search (which reads words, not fields) uses for it.
nonisolated struct PersonaSearchExample: Hashable, Sendable {
    /// What the person would say ("Payments to Kestrova over 10,000").
    let say: String
    /// The case search that finds it (each one parses: PersonaWalkEverydayTests).
    let caseQuery: String
    /// The same search as plain words, for the whole-library search.
    let words: String
}

/// One screen from Everything else named the way the profession names it.
nonisolated struct PersonaTool: Hashable, Sendable {
    let destination: Destination
    let name: String
    let what: String
}

/// The everyday words of each profession on Search, Ask, Settings, Help, Everything else and Professional Jobs.
nonisolated enum PersonaEveryday {

    /// The persona the screens speak for: a renderer's override (tests, previews), else the person's choice (read from
    /// AppDefaults.store, so the test host never reads the owner's preferences).
    static func resolve(_ override: WorkPersona? = nil) -> WorkPersona {
        override ?? WorkProfile.persona(AppDefaults.store) ?? .investigator
    }

    // MARK: Search

    static func searchExamples(_ p: WorkPersona) -> [PersonaSearchExample] {
        switch p {
        case .investigator:
            return [.init(say: "Everything that names Vikram Rao", caseQuery: "person:\"Vikram Rao\"", words: "\"Vikram Rao\""),
                    .init(say: "Approvals dated after 1 March 2024", caseQuery: "approved stated-after:2024-03-01", words: "approved"),
                    .init(say: "The words “without authorisation”", caseQuery: "\"without authorisation\"", words: "\"without authorisation\"")]
        case .lawyer:
            return [.init(say: "Which exhibits mention the notice?", caseQuery: "notice", words: "notice"),
                    .init(say: "“Without prejudice” correspondence", caseQuery: "\"without prejudice\"", words: "\"without prejudice\""),
                    .init(say: "Letters about termination before 1 June 2024", caseQuery: "termination stated-before:2024-06-01", words: "termination")]
        case .forensicAccountant:
            return [.init(say: "Payments to Kestrova over 10,000", caseQuery: "Kestrova amount:>=10000", words: "Kestrova payment"),
                    .init(say: "Invoice INV-2041 wherever it appears", caseQuery: "exact:INV-2041", words: "\"INV-2041\""),
                    .init(say: "Refunds and reversals", caseQuery: "refund OR reversal", words: "refund reversal")]
        case .journalist, .contentCreator:
            return [.init(say: "Every source quoting the mayor", caseQuery: "mayor AND said", words: "mayor said"),
                    .init(say: "“Declined to comment” replies", caseQuery: "\"declined to comment\" OR \"no comment\"", words: "\"declined to comment\""),
                    .init(say: "The figure 2.4 million", caseQuery: "\"2.4 million\"", words: "\"2.4 million\"")]
        case .researcher:
            return [.init(say: "Mentions of the 1857 treaty", caseQuery: "treaty AND 1857", words: "treaty 1857"),
                    .init(say: "“Sample size” in the studies", caseQuery: "\"sample size\"", words: "\"sample size\""),
                    .init(say: "Letters dated before 1900", caseQuery: "letter event-before:1900", words: "letter")]
        case .siu:
            return [.init(say: "Earlier claims by the claimant", caseQuery: "\"prior claim\" OR \"previous claim\"", words: "\"prior claim\""),
                    .init(say: "What was said about the date of loss", caseQuery: "\"date of loss\"", words: "\"date of loss\""),
                    .init(say: "Repair invoices over 5,000", caseQuery: "invoice amount:>=5000", words: "repair invoice")]
        case .compliance:
            return [.init(say: "The complaint and every reply to it", caseQuery: "complaint", words: "complaint"),
                    .init(say: "Messages that mention the conduct policy", caseQuery: "policy AND conduct", words: "conduct policy"),
                    .init(say: "Meetings after 12 May 2024", caseQuery: "meeting stated-after:2024-05-12", words: "meeting")]
        case .genealogist:
            return [.init(say: "Records for Ramesh Ghosh before 1900", caseQuery: "\"Ramesh Ghosh\" event-before:1900", words: "\"Ramesh Ghosh\""),
                    .init(say: "Baptism and marriage registers", caseQuery: "baptism OR marriage", words: "baptism marriage"),
                    .init(say: "Every spelling of Ghosh", caseQuery: "Ghosh OR Ghose", words: "Ghosh Ghose")]
        case .individual:
            return [.init(say: "My deposit payment", caseQuery: "deposit", words: "deposit"),
                    .init(say: "Everything from the landlord", caseQuery: "landlord", words: "landlord"),
                    .init(say: "Letters about the refund", caseQuery: "refund OR returned", words: "refund")]
        }
    }

    /// The line under the search heading: what this person looks for.
    static func searchHint(_ p: WorkPersona) -> String {
        switch p {
        case .investigator: return "Find a name, a date, an amount or the exact words a witness used in the statements, emails and notes."
        case .lawyer: return "Find what the exhibits, correspondence and statements say — a party, a date, a clause, the exact words."
        case .forensicAccountant: return "Find a counterparty, an invoice number, an amount or a date in the statements, invoices and ledgers."  // jargon-ok: the accountant's own word (their client's ledgers), not the app's ledger
        case .journalist, .contentCreator: return "Find who said what, a figure, a date or the exact words of a claim in your sources."
        case .researcher: return "Find a term, a name, a figure or a date in the papers, letters and data."
        case .siu: return "Find the claimant, the date of loss, an amount or an earlier claim in the claim documents."
        case .compliance: return "Find the complaint, a policy, a person or a meeting in the messages and records."
        case .genealogist: return "Find a name and its spellings, a place or a year in the registers, censuses and certificates."
        case .individual: return "Find a payment, a date, a letter or the exact words someone wrote in your papers."
        }
    }

    // MARK: Ask

    static func askExamples(_ p: WorkPersona) -> [String] {
        switch p {
        case .investigator: return ["Who approved the change to the delivery date?", "What did each witness say about the 9 March meeting?", "Which documents mention the missing invoice?"]
        case .lawyer: return ["When was the notice of termination served, and by whom?", "Where do the witness statements disagree on dates?", "What did each party say about the delivery terms?"]
        case .forensicAccountant: return ["Was invoice INV-2041 paid twice?", "Which transfers went to accounts not on the supplier list?", "How much was paid to Kestrova in all, and when?"]
        case .journalist, .contentCreator: return ["Who first made the claim that the contract was cancelled?", "Do two independent sources confirm the meeting?", "What did the company say when asked for comment?"]
        case .researcher: return ["What sample size does each study report?", "Which sources date the treaty to 1857?", "Where do the papers disagree on the effect?"]
        case .siu: return ["What does the claimant say happened on the date of loss?", "Did the claimant mention any earlier claims?", "Where does the repair estimate differ from the statement?"]
        case .compliance: return ["What did the complainant report, and when?", "Which policy does the complaint refer to?", "Who was at the 12 May meeting?"]
        case .genealogist: return ["Who are the parents named on the baptism record?", "Do the census and the death record agree on the birth year?", "Where did Ramesh Ghosh live in each census year?"]
        case .individual: return ["When did I pay the deposit, and how much?", "What did the landlord say about returning the deposit?", "Which of my letters got no reply?"]
        }
    }

    /// The composer's hint: one of their own questions.
    static func askPrompt(_ p: WorkPersona, inCase: Bool) -> String {
        // CS3: one complete phrase per case concept (no "this \(word)" built in code).
        let example = askExamples(p)[0]
        guard inCase else {
            return String(localized: "everyday.askPrompt.documents", defaultValue: "Ask about your documents — for example: \(example)", table: "Shell", bundle: L10n.bundle, comment: "Placeholder of the question box outside a case. The argument is an example question.")
        }
        return p.caseNoun.askPrompt(example: example)
    }

    // MARK: Everything else

    /// The screens this profession opens most, in its own words (the full list stays below them).
    static func dailyTools(_ p: WorkPersona) -> [PersonaTool] {
        switch p {
        case .investigator:
            return [.init(destination: .timeline, name: "Chronology of events", what: "Every dated event across your documents, in order."),
                    .init(destination: .dossier, name: "Everything about a person", what: "One person or company: what each document says about them."),
                    .init(destination: .registers, name: "Interview and records-request logs", what: "Statements taken and records requested, each entry with its history."),
                    .init(destination: .audit, name: "Custody and decision record", what: "Who handled what, and every decision made, in order."),
                    .init(destination: .authenticity, name: "Is this file genuine?", what: "A file's fingerprint, capture details and signs of editing."),
                    .init(destination: .redaction, name: "Redact a PDF", what: "Remove names or details for real before you share a document.")]
        case .lawyer:
            return [.init(destination: .privilegeStudio, name: "Privilege log", what: "Describe each withheld document and serve the log."),
                    .init(destination: .timeline, name: "Chronology", what: "Every dated event with the page it comes from."),
                    .init(destination: .compareDocs, name: "Compare documents", what: "Two drafts or statements side by side: where they agree and differ."),
                    .init(destination: .matrix, name: "One question to every document", what: "What each exhibit says on one point, cited."),
                    .init(destination: .review, name: "Contradictions to resolve", what: "Where the documents disagree, and what is missing."),
                    .init(destination: .redaction, name: "Redact before production", what: "Remove privileged or personal text for real.")]
        case .forensicAccountant:
            return [.init(destination: .fundFlow, name: "Where the money went", what: "Payer to payee across the statements, each line from its document."),
                    .init(destination: .faStudio, name: "Expert report", what: "Tracing method, sourced schedules, findings apart from opinion."),
                    .init(destination: .dataLab, name: "Transaction tables", what: "Sort, filter and test the rows; every cell opens its source."),
                    .init(destination: .compareDocs, name: "Compare statements", what: "Two statements or ledgers field by field."),  // jargon-ok: the accountant's own word (their client's ledgers), not the app's ledger
                    .init(destination: .timeline, name: "Chronology", what: "Payments, approvals and meetings in date order.")]
        case .journalist, .contentCreator:
            return [.init(destination: .jnStudio, name: "Fact-check and right of reply", what: "Each claim against its sources, replies and deadlines."),
                    .init(destination: .connections, name: "How two people are linked", what: "The chain of documents connecting two names."),
                    .init(destination: .authenticity, name: "Is this document genuine?", what: "Fingerprint, capture details and signs of editing."),
                    .init(destination: .timeline, name: "Timeline of the story", what: "What happened when, from every source."),
                    .init(destination: .dossier, name: "Everything about a person", what: "What each source says about one person or company.")]
        case .researcher:
            return [.init(destination: .rsStudio, name: "Evidence review", what: "Screening counts, one row per included source, a rated synthesis."),
                    .init(destination: .citations, name: "Citations", what: "Full note, short note and bibliography for a source."),
                    .init(destination: .matrix, name: "One question to every source", what: "What each paper says on one point, cited."),
                    .init(destination: .timeline, name: "Timeline", what: "Dated events at their real precision."),
                    .init(destination: .compareDocs, name: "Compare sources", what: "Two accounts side by side: where they agree and differ.")]
        case .siu:
            return [.init(destination: .siuStudio, name: "SIU report", what: "Red flags, loss chronology, discrepancies and the disposition."),
                    .init(destination: .timeline, name: "Loss chronology", what: "The policy, the loss and the claim in date order."),
                    .init(destination: .authenticity, name: "Is this photo or file genuine?", what: "Capture details and signs of editing."),
                    .init(destination: .compareDocs, name: "Compare statements", what: "The claimant's statements side by side."),
                    .init(destination: .connections, name: "How two parties are linked", what: "Shared addresses, accounts or names across the file.")]
        case .compliance:
            return [.init(destination: .hrStudio, name: "Workplace investigation report", what: "Mandate, allegations, evidence, credibility and findings."),
                    .init(destination: .registers, name: "Interview log", what: "Each interview and statement, with its history."),
                    .init(destination: .timeline, name: "Chronology", what: "The complaint, the meetings and the replies in order."),
                    .init(destination: .sopBoard, name: "Policies and procedures", what: "The procedures your process follows, checked over time."),
                    .init(destination: .redaction, name: "Redact before sharing", what: "Remove names and personal details for real.")]
        case .genealogist:
            return [.init(destination: .gnStudio, name: "Proof argument", what: "Research log, conflicts resolved, the written proof."),
                    .init(destination: .citations, name: "Source citations", what: "Full note, short note and bibliography for a record."),
                    .init(destination: .dossier, name: "Everything about a person", what: "Every record that names one ancestor."),
                    .init(destination: .connections, name: "How two people are related", what: "The chain of records between two names."),
                    .init(destination: .timeline, name: "Life events in order", what: "Births, marriages, census years and deaths.")]
        case .individual:
            return [.init(destination: .dsStudio, name: "Dispute file", what: "Your claim on paper, with the document behind each line."),
                    .init(destination: .timeline, name: "What happened when", what: "Every dated letter, payment and call, in order."),
                    .init(destination: .compareDocs, name: "Compare two letters", what: "What changed between two versions."),
                    .init(destination: .redaction, name: "Black out private details", what: "Remove account numbers or addresses before you send a copy."),
                    .init(destination: .inStudio, name: "Family emergency binder", what: "Key people, where each document lives, your instructions.")]
        }
    }

    // MARK: Help

    /// A working day for this profession, in steps that name the screens (Help ▸ the persona's recipe).
    static func workingDay(_ p: WorkPersona) -> String {
        let ask = askExamples(p)[0], find = searchExamples(p)[0].say
        let w = p.caseWord
        switch p {
        case .investigator:
            return "A working day: open the \(w) in Cases, add the new interview notes and documents (“Add documents…”), search for a name or exact words (“\(find)”), ask “\(ask)”, put what holds up into the chronology and the allegations, then export the case file report."
        case .lawyer:
            return "A working day: open the matter, add the new disclosure, search the exhibits (“\(find)”), ask “\(ask)”, mark privilege as you review, build the chronology from the pages, then export the matter report, the exhibit list or the privilege log."
        case .forensicAccountant:
            return "A working day: open the engagement, import the new statements, search for a counterparty or amount (“\(find)”), ask “\(ask)”, trace the money and record each finding with its schedule, then export the engagement report."
        case .journalist, .contentCreator:
            return "A working day: open the story, add the new sources, search for the claim's words (“\(find)”), ask “\(ask)”, record each claim's verdict and the right of reply, then export the claim table or the fact-check memo."
        case .researcher:
            return "A working day: open the project, add the papers and data, search for a term (“\(find)”), ask “\(ask)”, record what each source supports, then export the research report."
        case .siu:
            return "A working day: open the claim, add the statements and invoices, search for red-flag words (“\(find)”), ask “\(ask)”, record each red flag with its evidence, then export the claim file report or the SIU referral."
        case .compliance:
            return "A working day: open the case, add the complaint and the interview notes, search the messages (“\(find)”), ask “\(ask)”, record findings against each allegation and the corrective actions, then export the investigation report."
        case .genealogist:
            return "A working day: open the research case, add the new records, search a name and its spellings (“\(find)”), ask “\(ask)”, resolve conflicts between records in writing, then export the proof report or the proof argument."
        case .individual:
            return "A working day: open your file, add the letters, receipts and emails, search for a payment or a date (“\(find)”), ask “\(ask)”, note each point with the paper that shows it, then export your file to send to whoever decides."
        }
    }

    /// Persona walk follow-up 2026-12-08 — help in the person's own words. The registry (and the generated manual) quote
    /// the investigator's control names; the screens show each persona its own ("New matter…", "Ask about this matter",
    /// "Search my file's papers", "Guided steps"), so Help says those. Only quoted names change; an investigator's or
    /// compliance investigator's help is unchanged.
    static func personalised(_ text: String, _ p: WorkPersona) -> String {
        // CS3c: Help is shown in the interface language (HelpTopic.localized), so the names replaced are the interface's
        // own; a paragraph not yet translated is English, so the English names are replaced too.
        var t = personalisedNames(text, p, bundle: L10n.englishBundle)
        // Get started's second step opens with what it does: "Start a case." → "Start a matter." (English wording only).
        let mineEn = ShellWords.for(p, bundle: L10n.englishBundle)
        if mineEn.caseWord != ShellWords.for(.investigator, bundle: L10n.englishBundle).caseWord {
            t = t.replacingOccurrences(of: "Start a case. ", with: "Start \(mineEn.oneCase). ")
        }
        if !HelpText.speaksEnglish { t = personalisedNames(t, p, bundle: L10n.bundle) }
        return t
    }

    /// The control names of one language: the investigator's quoted names → this persona's.
    private static func personalisedNames(_ text: String, _ p: WorkPersona, bundle: Bundle) -> String {
        let mine = ShellWords.for(p, bundle: bundle), base = ShellWords.for(.investigator, bundle: bundle)
        guard mine.caseWord != base.caseWord || mine.jobsTitle != base.jobsTitle else { return text }
        var t = text
        let pairs: [(String, String)] = [
            (base.newLabel, mine.newLabel), (base.askCaseLabel, mine.askCaseLabel),
            (base.searchCaseLabel, mine.searchCaseLabel), (base.autoFillLabel, mine.autoFillLabel),
        ]
        for (from, to) in pairs where from != to {
            t = t.replacingOccurrences(of: "“\(from)”", with: "“\(to)”")
            t = t.replacingOccurrences(of: "„\(from)“", with: "„\(to)“")
            t = t.replacingOccurrences(of: "«\u{00A0}\(from)\u{00A0}»", with: "«\u{00A0}\(to)\u{00A0}»")
            t = t.replacingOccurrences(of: "「\(from)」", with: "「\(to)」")
            t = t.replacingOccurrences(of: "\"\(from)\"", with: "\"\(to)\"")
        }
        if mine.jobsTitle != base.jobsTitle { t = t.replacingOccurrences(of: base.jobsTitle, with: mine.jobsTitle) }
        return t
    }

    /// A help topic in the person's own words (title, summary, steps and notes; its id, controls and links are unchanged).
    static func personalised(_ topic: HelpTopic, _ p: WorkPersona) -> HelpTopic {
        HelpTopic(id: topic.id, kind: topic.kind, title: personalised(topic.title, p), summary: personalised(topic.summary, p),
                  steps: topic.steps.map { personalised($0, p) }, notes: topic.notes.map { personalised($0, p) },
                  controls: topic.controls, destination: topic.destination, keywords: topic.keywords, persona: topic.persona)
    }

    /// The WorkPersona behind a help recipe's profession (HelpRegistry.personaOrder).
    static func persona(applicationID: ApplicationDefinitionID) -> WorkPersona? { WorkPersona(applicationID: applicationID) }

    /// The help recipes with this person's own first; the others follow in the mandate's order (nothing is left out).
    static func recipesFirst(_ recipes: [HelpTopic], persona p: WorkPersona) -> [HelpTopic] {
        guard let label = HelpRegistry.personaOrder.first(where: { $0.applicationID == p.applicationID })?.label else { return recipes }
        return recipes.filter { $0.persona == label } + recipes.filter { $0.persona != label }
    }

    /// The help recipe of this persona's profession (nil for a persona without one, the content creator).
    static func recipeID(_ p: WorkPersona) -> String? {
        HelpRegistry.personaRecipes.first { t in HelpRegistry.personaOrder.contains { $0.label == t.persona && $0.applicationID == p.applicationID } }?.id
    }

    // MARK: Settings

    /// The line under Settings' title: what is set here, in plain words.
    static func settingsLead(_ p: WorkPersona) -> String {
        if p == .investigator {
            return String(localized: "everyday.settingsLead.investigator", defaultValue: "Who you are and the work you do (Your work), whether answers stay on this Mac or may use AI online, your backups and your subscription. Nothing here is needed to start an investigation; the rarely needed options are under Advanced.", table: "Shell", bundle: L10n.bundle, comment: "Line under the Settings title (investigator)")
        }
        switch p.caseNoun {
        case .case: return String(localized: "everyday.settingsLead.case", defaultValue: "Who you are and the work you do (Your work), whether answers stay on this Mac or may use AI online, your backups and your subscription. Nothing here is needed to start a case; the rarely needed options are under Advanced.", table: "Shell", bundle: L10n.bundle, comment: "Line under the Settings title (case)")
        case .matter: return String(localized: "everyday.settingsLead.matter", defaultValue: "Who you are and the work you do (Your work), whether answers stay on this Mac or may use AI online, your backups and your subscription. Nothing here is needed to start a matter; the rarely needed options are under Advanced.", table: "Shell", bundle: L10n.bundle, comment: "Line under the Settings title (matter)")
        case .story: return String(localized: "everyday.settingsLead.story", defaultValue: "Who you are and the work you do (Your work), whether answers stay on this Mac or may use AI online, your backups and your subscription. Nothing here is needed to start a story; the rarely needed options are under Advanced.", table: "Shell", bundle: L10n.bundle, comment: "Line under the Settings title (story)")
        case .project: return String(localized: "everyday.settingsLead.project", defaultValue: "Who you are and the work you do (Your work), whether answers stay on this Mac or may use AI online, your backups and your subscription. Nothing here is needed to start a project; the rarely needed options are under Advanced.", table: "Shell", bundle: L10n.bundle, comment: "Line under the Settings title (project)")
        case .claim: return String(localized: "everyday.settingsLead.claim", defaultValue: "Who you are and the work you do (Your work), whether answers stay on this Mac or may use AI online, your backups and your subscription. Nothing here is needed to start a claim; the rarely needed options are under Advanced.", table: "Shell", bundle: L10n.bundle, comment: "Line under the Settings title (claim)")
        case .engagement: return String(localized: "everyday.settingsLead.engagement", defaultValue: "Who you are and the work you do (Your work), whether answers stay on this Mac or may use AI online, your backups and your subscription. Nothing here is needed to start an engagement; the rarely needed options are under Advanced.", table: "Shell", bundle: L10n.bundle, comment: "Line under the Settings title (engagement)")
        case .researchCase: return String(localized: "everyday.settingsLead.researchCase", defaultValue: "Who you are and the work you do (Your work), whether answers stay on this Mac or may use AI online, your backups and your subscription. Nothing here is needed to start a research case; the rarely needed options are under Advanced.", table: "Shell", bundle: L10n.bundle, comment: "Line under the Settings title (researchCase)")
        case .ownFile: return String(localized: "everyday.settingsLead.ownFile", defaultValue: "Who you are and the work you do (Your work), whether answers stay on this Mac or may use AI online, your backups and your subscription. Nothing here is needed to start a file; the rarely needed options are under Advanced.", table: "Shell", bundle: L10n.bundle, comment: "Line under the Settings title (ownFile)")
        }
    }

    // MARK: Professional Jobs

    /// The line under "Your profession" on Professional Jobs.
    static func jobsLead(_ p: WorkPersona) -> String {
        if p == .investigator {
            return String(localized: "everyday.jobsLead.investigator", defaultValue: "The jobs of your work, in the order they are done: open an investigation first, then run its jobs one phase at a time. Each card says what it needs and what it gives you.", table: "Shell", bundle: L10n.bundle, comment: "Line under Your profession on Professional Jobs (investigator)")
        }
        switch p.caseNoun {
        case .case: return String(localized: "everyday.jobsLead.case", defaultValue: "The jobs of your work, in the order they are done: open a case first, then run its jobs one phase at a time. Each card says what it needs and what it gives you.", table: "Shell", bundle: L10n.bundle, comment: "Line under Your profession on Professional Jobs (case)")
        case .matter: return String(localized: "everyday.jobsLead.matter", defaultValue: "The jobs of your work, in the order they are done: open a matter first, then run its jobs one phase at a time. Each card says what it needs and what it gives you.", table: "Shell", bundle: L10n.bundle, comment: "Line under Your profession on Professional Jobs (matter)")
        case .story: return String(localized: "everyday.jobsLead.story", defaultValue: "The jobs of your work, in the order they are done: open a story first, then run its jobs one phase at a time. Each card says what it needs and what it gives you.", table: "Shell", bundle: L10n.bundle, comment: "Line under Your profession on Professional Jobs (story)")
        case .project: return String(localized: "everyday.jobsLead.project", defaultValue: "The jobs of your work, in the order they are done: open a project first, then run its jobs one phase at a time. Each card says what it needs and what it gives you.", table: "Shell", bundle: L10n.bundle, comment: "Line under Your profession on Professional Jobs (project)")
        case .claim: return String(localized: "everyday.jobsLead.claim", defaultValue: "The jobs of your work, in the order they are done: open a claim first, then run its jobs one phase at a time. Each card says what it needs and what it gives you.", table: "Shell", bundle: L10n.bundle, comment: "Line under Your profession on Professional Jobs (claim)")
        case .engagement: return String(localized: "everyday.jobsLead.engagement", defaultValue: "The jobs of your work, in the order they are done: open an engagement first, then run its jobs one phase at a time. Each card says what it needs and what it gives you.", table: "Shell", bundle: L10n.bundle, comment: "Line under Your profession on Professional Jobs (engagement)")
        case .researchCase: return String(localized: "everyday.jobsLead.researchCase", defaultValue: "The jobs of your work, in the order they are done: open a research case first, then run its jobs one phase at a time. Each card says what it needs and what it gives you.", table: "Shell", bundle: L10n.bundle, comment: "Line under Your profession on Professional Jobs (researchCase)")
        case .ownFile: return String(localized: "everyday.jobsLead.ownFile", defaultValue: "The jobs of your work, in the order they are done: open a file first, then run its jobs one phase at a time. Each card says what it needs and what it gives you.", table: "Shell", bundle: L10n.bundle, comment: "Line under Your profession on Professional Jobs (ownFile)")
        }
    }

    /// "a matter", "an engagement", "an investigation" (Home's Start button without its verb).
    static func oneCase(_ p: WorkPersona) -> String {
        p == .investigator ? String(localized: "persona.investigator.indefinite", defaultValue: "an investigation", table: "Shell", bundle: L10n.bundle, comment: "One investigation with its indefinite article, used on its own.")
            : p.caseNoun.indefinite()
    }
}

// MARK: - Environment

private struct PersonaOverrideKey: EnvironmentKey {
    static let defaultValue: WorkPersona? = nil
}

extension EnvironmentValues {
    /// A persona to speak for instead of the person's chosen one — set by off-screen renders and previews, so they never
    /// write the person's preferences. nil in the app: the chosen persona is used.
    var personaOverride: WorkPersona? {
        get { self[PersonaOverrideKey.self] }
        set { self[PersonaOverrideKey.self] = newValue }
    }
}
