//
//  ShellWords.swift
//  Kalsmritikosh
//
//  Persona walk 2026-12-07 (the window shell): the sidebar, Home, the list of cases and New case in each persona's own
//  words. A lawyer works on matters, a journalist on stories, someone with their own dispute on "my files"; only the
//  professions that take in reports (investigators, SIU, compliance, lawyers, forensic accountants) see intake, triage
//  and legal-hold counts. Read from the test host's own preferences in tests (AppDefaults.store).
//
//  CS3 (owner 2026-12-10, Deep Engineering §3): every label is a complete translated phrase of a stable concept — the
//  persona's case noun (`CaseNoun`, keys `noun.<concept>.<phrase>`) or the persona itself (`persona.<id>.<phrase>`), in the
//  `Shell` string table. Nothing here compares words, adds articles or derives one label from another.
//

import Foundation

public nonisolated struct ShellWords: Sendable, Equatable {
    /// The persona these words speak for (nil: none chosen — the investigator's words).
    public let persona: WorkPersona?
    /// The concept behind the persona's word for one case.
    public let noun: CaseNoun
    /// The concept's stable English word ("matter", "story", "research case") — an identifier for tests, logs and the English
    /// help; never shown in another language.
    public var caseWord: String { noun.conceptWord }
    /// The list's name in the sidebar and its heading ("Matters", "My files").
    public let casesTitle: String
    /// The line under the list's heading.
    public let casesLead: String
    /// Home's first button ("Start a matter").
    public let startLabel: String
    /// Home's second button ("Resume a matter").
    public let resumeLabel: String
    /// The list's New button ("New matter…").
    public let newLabel: String
    /// Opening the selected one ("Open matter").
    public let openLabel: String
    /// Whether this work takes in reports: intake, triage and legal holds are part of their day.
    public let takesInReports: Bool
    /// The bundle the words came from (the interface language, or English for the English help).
    let bundle: Bundle

    public static func current(_ d: UserDefaults = AppDefaults.store) -> ShellWords { .for(WorkProfile.persona(d)) }

    public static func == (a: ShellWords, b: ShellWords) -> Bool {
        a.persona ?? .investigator == b.persona ?? .investigator && a.bundle == b.bundle
    }

    // MARK: Inside a case (persona walk follow-up 2026-12-08)
    //
    // The investigator's names stay the defaults: Help, the guide and the generated manual quote them, and GuideView says
    // them in the person's own words (PersonaEveryday.personalised). Someone with their own dispute works on "my file".

    /// The case's search button ("Search matter evidence", "Search the story's sources").
    public var searchCaseLabel: String { noun.searchButton(bundle) }
    /// The case's Ask button ("Ask about this matter", "Ask about my file").
    public var askCaseLabel: String { noun.askButton(bundle) }
    /// The case's Auto-fill button ("Auto-fill this matter", "Auto-fill my file").
    public var autoFillLabel: String { noun.autoFillButton(bundle) }
    /// The case map's search menu ("Search this case", "Search this matter", "Search my file") — GUI walk 2026-12-08.
    public var searchMenuLabel: String { noun.searchMenu(bundle) }
    /// The case map's tools menu ("Case tools", "Matter tools", "My file's tools") — GUI walk 2026-12-08.
    public var toolsMenuLabel: String { noun.toolsMenu(bundle) }
    /// Map story P5 — the case map's "Draw the story" ("Draw the matter's story", "Draw the story's trail", "Draw my file").
    public var drawStoryLabel: String { noun.drawStory(bundle) }
    /// The list's first column ("Case", "Matter", "Research case", "My file").
    public var caseColumn: String { noun.column(bundle) }
    /// "this matter", "my file".
    public var thisCase: String { noun.this(bundle) }
    /// The palette's extra search words for the list (the interface language's and the English ones).
    public var commandAliases: [String] {
        let local = noun.commandAliases(bundle), english = noun.commandAliases(L10n.englishBundle)
        return Self.splitAliases(local) + (local == english ? [] : Self.splitAliases(english))
    }
    /// What VoiceOver says for one row of the list ("Matter: Supplier payments"); the title stays as written.
    public func spokenRow(_ title: String) -> String { noun.spoken(title, bundle) }

    /// How urgent a case is: "Severity" where reports are rated, "Priority" for everyone else (the same stored value).
    public var severityTitle: String {
        takesInReports ? String(localized: "shell.severity", defaultValue: "Severity", table: "Shell", bundle: bundle, comment: "Field title: how serious a reported case is.")
            : String(localized: "shell.priority", defaultValue: "Priority", table: "Shell", bundle: bundle, comment: "Field title: how urgent a piece of work is (the same stored value as Severity).")
    }

    /// Professional Jobs under the person's own name for it. Someone sorting out their own dispute has no profession;
    /// the screen (and its destination) is the same.
    public var jobsTitle: String {
        noun == .ownFile ? String(localized: "shell.jobs.guided", defaultValue: "Guided steps", table: "Shell", bundle: bundle, comment: "Sidebar item: the step-by-step jobs, for a private person with no profession.")
            : String(localized: "shell.jobs.professional", defaultValue: "Professional Jobs", table: "Shell", bundle: bundle, comment: "Sidebar item: the jobs of the person's profession.")
    }

    /// A stage as this persona says it. Intake and triage are the daily words of work that takes in reports; for a
    /// story, a project, a family question or one's own file the same stages are "Just started" and "Deciding".
    public func stageLabel(_ stage: CaseStage) -> String {
        if !takesInReports {
            switch stage {
            case .intake: return String(localized: "shell.stage.justStarted", defaultValue: "Just started", table: "Shell", bundle: bundle, comment: "Stage name for work that takes in no reports (the stored stage is Intake).")
            case .triage: return String(localized: "shell.stage.deciding", defaultValue: "Deciding", table: "Shell", bundle: bundle, comment: "Stage name for work that takes in no reports (the stored stage is Triage).")
            default: break
            }
        }
        // CS3: the stage's name on screen (the stored value and the report's English word are `CaseStage.label`).
        switch stage {
        case .intake: return String(localized: "shell.stage.intake", defaultValue: "Intake", table: "Shell", bundle: bundle, comment: "Name of the case stage Intake on screen.")
        case .triage: return String(localized: "shell.stage.triage", defaultValue: "Triage", table: "Shell", bundle: bundle, comment: "Name of the case stage Triage on screen.")
        case .open: return String(localized: "shell.stage.open", defaultValue: "Open", table: "Shell", bundle: bundle, comment: "Name of the case stage Open on screen.")
        case .inProgress: return String(localized: "shell.stage.inProgress", defaultValue: "In progress", table: "Shell", bundle: bundle, comment: "Name of the case stage In progress on screen.")
        case .onHold: return String(localized: "shell.stage.onHold", defaultValue: "On hold", table: "Shell", bundle: bundle, comment: "Name of the case stage On hold on screen.")
        case .findings: return String(localized: "shell.stage.findings", defaultValue: "Findings", table: "Shell", bundle: bundle, comment: "Name of the case stage Findings on screen.")
        case .closed: return String(localized: "shell.stage.closed", defaultValue: "Closed", table: "Shell", bundle: bundle, comment: "Name of the case stage Closed on screen.")
        case .declined: return String(localized: "shell.stage.declined", defaultValue: "Declined", table: "Shell", bundle: bundle, comment: "Name of the case stage Declined on screen.")
        case .referred: return String(localized: "shell.stage.referred", defaultValue: "Referred", table: "Shell", bundle: bundle, comment: "Name of the case stage Referred on screen.")
        }
    }

    /// "a matter", "an engagement", "my file" — the case noun on its own.
    public var oneCase: String {
        noun == .ownFile ? String(localized: "noun.ownFile.mine", defaultValue: "my file", table: "Shell", bundle: bundle, comment: "The person's own file, used on its own.")
            : noun.indefinite(bundle)
    }

    public static func `for`(_ persona: WorkPersona?) -> ShellWords { .for(persona, bundle: L10n.bundle) }

    /// The words in a given bundle (the English help personalisation uses `L10n.englishBundle`).
    public static func `for`(_ persona: WorkPersona?, bundle b: Bundle) -> ShellWords {
        let noun = persona?.caseNoun ?? .case
        let start = persona == .investigator || persona == nil
            ? String(localized: "persona.investigator.start", defaultValue: "Start an investigation", table: "Shell", bundle: b, comment: "Home button for an investigator: start a new investigation.")
            : noun.startLabel(b)
        let takes: Bool
        switch persona {
        case .investigator?, .siu?, .compliance?, .lawyer?, .forensicAccountant?, nil: takes = true
        default: takes = false
        }
        return ShellWords(persona: persona, noun: noun, casesTitle: noun.plural(b), casesLead: casesLead(persona, b), startLabel: start,
                          resumeLabel: noun.resumeLabel(b), newLabel: noun.newLabel(b), openLabel: noun.openLabel(b), takesInReports: takes, bundle: b)
    }

    /// The line under the list's heading, per profession.
    static func casesLead(_ persona: WorkPersona?, _ b: Bundle) -> String {
        switch persona {
        case .lawyer?: return String(localized: "persona.lawyer.casesLead", defaultValue: "Every matter you are working on — what needs you next is at the top.", table: "Shell", bundle: b, comment: "Line under the Matters heading (lawyer).")
        case .journalist?: return String(localized: "persona.journalist.casesLead", defaultValue: "Every story you are checking — what needs you next is at the top.", table: "Shell", bundle: b, comment: "Line under the Stories heading (journalist).")
        case .researcher?, .contentCreator?: return String(localized: "persona.researcher.casesLead", defaultValue: "Every project you are researching — what needs you next is at the top.", table: "Shell", bundle: b, comment: "Line under the Projects heading (researcher).")
        case .siu?: return String(localized: "persona.siu.casesLead", defaultValue: "Every claim under review, from referral to decision — what needs you next is at the top.", table: "Shell", bundle: b, comment: "Line under the Claims heading (insurance SIU).")
        case .forensicAccountant?: return String(localized: "persona.forensicAccountant.casesLead", defaultValue: "Every engagement — what needs you next is at the top.", table: "Shell", bundle: b, comment: "Line under the Engagements heading (forensic accountant).")
        case .genealogist?: return String(localized: "persona.genealogist.casesLead", defaultValue: "Every family question you are proving — what needs you next is at the top.", table: "Shell", bundle: b, comment: "Line under the Research cases heading (genealogist).")
        case .individual?: return String(localized: "persona.individual.casesLead", defaultValue: "Each thing you are sorting out, with its papers — what needs you next is at the top.", table: "Shell", bundle: b, comment: "Line under the My files heading (a private person).")
        case .compliance?: return String(localized: "persona.compliance.casesLead", defaultValue: "Every complaint and concern from intake to closure — what needs you next is at the top.", table: "Shell", bundle: b, comment: "Line under the Cases heading (HR or compliance).")
        case .investigator?, nil: return String(localized: "persona.investigator.casesLead", defaultValue: "Every investigation from intake to closure — what needs you next is at the top.", table: "Shell", bundle: b, comment: "Line under the Cases heading (investigator).")
        }
    }

    static func splitAliases(_ s: String) -> [String] {
        s.split(whereSeparator: { $0 == "," || $0 == "、" || $0 == "，" }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}

extension Destination {
    /// Everything else's names in everyday words where the screen's own name is the engine's (persona walk follow-up
    /// 2026-12-08). The ⌘K palette finds a screen by either name; the destination and its own title are unchanged.
    nonisolated static var plainNames: [Destination: String] { plainNames(L10n.bundle) }

    nonisolated static func plainNames(_ b: Bundle) -> [Destination: String] {
        [
            .workCenter: String(localized: "dest.plain.workCenter", defaultValue: "Guided workflows", table: "Shell", bundle: b, comment: "Everyday name of the Work Center screen."),
            .dataLab: String(localized: "dest.plain.dataLab", defaultValue: "Result tables", table: "Shell", bundle: b, comment: "Everyday name of the DataLab screen."),
            .matrix: String(localized: "dest.plain.matrix", defaultValue: "One question to every document", table: "Shell", bundle: b, comment: "Everyday name of the Cross-Doc Matrix screen."),
            .compareDocs: String(localized: "dest.plain.compareDocs", defaultValue: "Compare documents", table: "Shell", bundle: b, comment: "Everyday name of the Compare Documents screen."),
            .explore: String(localized: "dest.plain.explore", defaultValue: "Map of who connects to whom", table: "Shell", bundle: b, comment: "Everyday name of the Explore screen."),
            .fundFlow: String(localized: "dest.plain.fundFlow", defaultValue: "Where the money went", table: "Shell", bundle: b, comment: "Everyday name of the Fund Flow screen."),
            .emailThreads: String(localized: "dest.plain.emailThreads", defaultValue: "Email conversations", table: "Shell", bundle: b, comment: "Everyday name of the Email Threads screen."),
            .story: String(localized: "dest.plain.story", defaultValue: "The whole story of a subject", table: "Shell", bundle: b, comment: "Everyday name of the Case Story screen."),
            .history: String(localized: "dest.plain.history", defaultValue: "What happened, told in order", table: "Shell", bundle: b, comment: "Everyday name of the History screen."),
            .reasoning: String(localized: "dest.plain.reasoning", defaultValue: "Root-cause analysis", table: "Shell", bundle: b, comment: "Everyday name of the Reasoning Studio screen."),
            .hypotheses: String(localized: "dest.plain.hypotheses", defaultValue: "Weigh explanations", table: "Shell", bundle: b, comment: "Everyday name of the Competing Hypotheses screen."),
            .privilegeStudio: String(localized: "dest.plain.privilegeStudio", defaultValue: "Privilege log", table: "Shell", bundle: b, comment: "Everyday name of the Privilege Log screen."),
            .jnStudio: String(localized: "dest.plain.jnStudio", defaultValue: "Fact-check", table: "Shell", bundle: b, comment: "Everyday name of the journalist's Fact-Check screen."),
            .sopBoard: String(localized: "dest.plain.sopBoard", defaultValue: "Procedures followed", table: "Shell", bundle: b, comment: "Everyday name of the Compliance Board screen."),
            .insights: String(localized: "dest.plain.insights", defaultValue: "Gaps and patterns", table: "Shell", bundle: b, comment: "Everyday name of the Insights screen."),
            .knowledge: String(localized: "dest.plain.knowledge", defaultValue: "People, places and events", table: "Shell", bundle: b, comment: "Everyday name of the Knowledge screen."),
            .assertions: String(localized: "dest.plain.assertions", defaultValue: "Statements found in the documents", table: "Shell", bundle: b, comment: "Everyday name of the Assertions screen."),
            .audit: String(localized: "dest.plain.audit", defaultValue: "Custody and decision record", table: "Shell", bundle: b, comment: "Everyday name of the Audit screen."),
            .verifyReceipt: String(localized: "dest.plain.verifyReceipt", defaultValue: "Check an export receipt", table: "Shell", bundle: b, comment: "Everyday name of the Verify Receipt screen."),
            .freshness: String(localized: "dest.plain.freshness", defaultValue: "Facts to check again", table: "Shell", bundle: b, comment: "Everyday name of the Freshness screen."),
            .trends: String(localized: "dest.plain.trends", defaultValue: "Patterns over time", table: "Shell", bundle: b, comment: "Everyday name of the Trends screen."),
            .query: String(localized: "dest.plain.query", defaultValue: "Precise search", table: "Shell", bundle: b, comment: "Everyday name of the Query screen."),
            .sutra: String(localized: "dest.plain.sutra", defaultValue: "Rules each job follows", table: "Shell", bundle: b, comment: "Everyday name of the Constitution screen."),
            .dossier: String(localized: "dest.plain.dossier", defaultValue: "Everything about a person", table: "Shell", bundle: b, comment: "Everyday name of the Dossier screen."),
            .convert: String(localized: "dest.plain.convert", defaultValue: "Convert files", table: "Shell", bundle: b, comment: "Everyday name of the Convert screen."),
            .authenticity: String(localized: "dest.plain.authenticity", defaultValue: "Is a file genuine?", table: "Shell", bundle: b, comment: "Everyday name of the Authenticity screen."),
            .redaction: String(localized: "dest.plain.redaction", defaultValue: "Redact a PDF", table: "Shell", bundle: b, comment: "Everyday name of the Redaction screen."),
        ]
    }

    /// The screen's name as this persona sees it where the sidebar and lists show it ("Matters" for Cases, "Guided steps"
    /// for Professional Jobs when sorting out one's own dispute). The destination and its palette entry keep `title`.
    func personaTitle(_ words: ShellWords) -> String {
        switch self {
        case .cases: return words.casesTitle
        case .work: return words.jobsTitle
        // UI review M10 (2026-12-18): the window title says "Help", as the sidebar row does (the palette keeps "Guide").
        case .guide: return NavHome.help.title
        default: return self.title
        }
    }
}

/// CS3d — one English word, two meanings: each meaning has its own catalogue key, so each language can say it right.
enum ActionWords {
    /// "Dismiss" = close a message, notice or error (nothing is decided).
    static var dismissNotice: String {
        String(localized: "action.dismiss.notice", defaultValue: "Dismiss", bundle: L10n.bundle,
               comment: "Button that closes (hides) a message, notice or error line. Nothing is rejected or decided. Not the \"reject a finding\" meaning.")
    }

    /// "Dismiss" = reject or set aside a finding, contradiction, gap or proposal (a recorded review decision).
    static var dismissFinding: String {
        String(localized: "action.dismiss.finding", defaultValue: "Dismiss", bundle: L10n.bundle,
               comment: "Button that rejects / sets aside a finding, contradiction, gap or proposal — a recorded review decision, usually with a reason. Not \"close a message\".")
    }

    static var confirmFinding: String {
        String(localized: "Confirm", bundle: L10n.bundle, comment: "Button: confirm a finding or contradiction (a recorded review decision).")
    }

    static var deferFinding: String {
        String(localized: "Defer", bundle: L10n.bundle, comment: "Button: leave a finding or contradiction waiting for a decision.")
    }
}
