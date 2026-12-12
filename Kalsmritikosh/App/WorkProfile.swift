//
//  WorkProfile.swift
//  Kalsmritikosh
//
//  Owner 2026-12-06: "let we have a persona chooser and subject chooser … for each persona and subject … a dedicated path so
//  when each persona choose it will fill by the required and their known environment like they do their work everyday".
//  One persona (the person's profession) and one subject (what the case is about) replace the three overlapping choices the
//  app had (the sidebar focus, the Professional Jobs profession, onboarding's "What are you investigating?"). Choosing them
//  writes those older settings too, so every screen that reads them follows; a person who chose before keeps their choice
//  (mapped from the older settings on first read).
//
//  The persona brings the person's everyday world: their own word for a case, the case tools they use daily (listed first),
//  their usual outputs, and what auto-fill also does for them (a lawyer's exhibit list). The subject brings the work plan:
//  the case template (plan, tasks with due dates, starter issues) — the same templates as before.
//

import Foundation

public nonisolated enum WorkPersona: String, CaseIterable, Identifiable, Sendable {
    case investigator, lawyer, journalist, researcher, siu, forensicAccountant, compliance, genealogist, individual, contentCreator
    public var id: String { rawValue }

    public var title: String { title(L10n.bundle) }

    /// CS3: the profession's name in the interface language (`persona.<id>.title`, Shell table).
    public func title(_ b: Bundle) -> String {
        switch self {
        case .investigator: return String(localized: "persona.investigator.title", defaultValue: "Investigator", table: "Shell", bundle: b, comment: "Name of the profession investigator in the profession chooser.")
        case .lawyer: return String(localized: "persona.lawyer.title", defaultValue: "Lawyer or litigation support", table: "Shell", bundle: b, comment: "Name of the profession lawyer in the profession chooser.")
        case .journalist: return String(localized: "persona.journalist.title", defaultValue: "Journalist or fact-checker", table: "Shell", bundle: b, comment: "Name of the profession journalist in the profession chooser.")
        case .researcher: return String(localized: "persona.researcher.title", defaultValue: "Researcher", table: "Shell", bundle: b, comment: "Name of the profession researcher in the profession chooser.")
        case .siu: return String(localized: "persona.siu.title", defaultValue: "Insurance investigator (SIU)", table: "Shell", bundle: b, comment: "Name of the profession siu in the profession chooser.")
        case .forensicAccountant: return String(localized: "persona.forensicAccountant.title", defaultValue: "Forensic accountant", table: "Shell", bundle: b, comment: "Name of the profession forensicAccountant in the profession chooser.")
        case .compliance: return String(localized: "persona.compliance.title", defaultValue: "Compliance or HR", table: "Shell", bundle: b, comment: "Name of the profession compliance in the profession chooser.")
        case .genealogist: return String(localized: "persona.genealogist.title", defaultValue: "Genealogist", table: "Shell", bundle: b, comment: "Name of the profession genealogist in the profession chooser.")
        case .individual: return String(localized: "persona.individual.title", defaultValue: "Someone sorting out their own matter", table: "Shell", bundle: b, comment: "Name of the profession individual in the profession chooser.")
        case .contentCreator: return String(localized: "persona.contentCreator.title", defaultValue: "Writer or content creator", table: "Shell", bundle: b, comment: "Name of the profession contentCreator in the profession chooser.")
        }
    }

    /// Their working day, in their words (shown under the title).
    public var everyday: String { everyday(L10n.bundle) }

    public func everyday(_ b: Bundle) -> String {
        switch self {
        case .investigator: return String(localized: "persona.investigator.everyday", defaultValue: "Interviews, evidence, a chronology and a report that holds up — with custody of every source.", table: "Shell", bundle: b, comment: "One line under the profession investigator in the chooser: their working day.")
        case .lawyer: return String(localized: "persona.lawyer.everyday", defaultValue: "Matters, chronologies, exhibit bundles and privilege — facts tied to the page they come from.", table: "Shell", bundle: b, comment: "One line under the profession lawyer in the chooser: their working day.")
        case .journalist: return String(localized: "persona.journalist.everyday", defaultValue: "Claims checked against sources, people named correctly, right of reply recorded.", table: "Shell", bundle: b, comment: "One line under the profession journalist in the chooser: their working day.")
        case .researcher: return String(localized: "persona.researcher.everyday", defaultValue: "What the papers and data actually say, with every quote traceable.", table: "Shell", bundle: b, comment: "One line under the profession researcher in the chooser: their working day.")
        case .siu: return String(localized: "persona.siu.everyday", defaultValue: "Claim files, red flags, recorded statements and a referral that stands up.", table: "Shell", bundle: b, comment: "One line under the profession siu in the chooser: their working day.")
        case .forensicAccountant: return String(localized: "persona.forensicAccountant.everyday", defaultValue: "Money traced through statements and ledgers, every figure with its schedule.", table: "Shell", bundle: b, comment: "One line under the profession forensicAccountant in the chooser: their working day.")
        case .compliance: return String(localized: "persona.compliance.everyday", defaultValue: "Complaints and policy breaches handled fairly, decided on the record, with corrective actions.", table: "Shell", bundle: b, comment: "One line under the profession compliance in the chooser: their working day.")
        case .genealogist: return String(localized: "persona.genealogist.everyday", defaultValue: "Who is who across records, proven step by step.", table: "Shell", bundle: b, comment: "One line under the profession genealogist in the chooser: their working day.")
        case .individual: return String(localized: "persona.individual.everyday", defaultValue: "Your own dispute — a claim, a deposit, a job — your papers put in order.", table: "Shell", bundle: b, comment: "One line under the profession individual in the chooser: their working day.")
        case .contentCreator: return String(localized: "persona.contentCreator.everyday", defaultValue: "Research for a piece, with the sources behind every line.", table: "Shell", bundle: b, comment: "One line under the profession contentCreator in the chooser: their working day.")
        }
    }

    /// CS3 — the concept behind their word for a case (every phrase built from it is a complete translated phrase).
    public var caseNoun: CaseNoun {
        switch self {
        case .lawyer: return .matter
        case .journalist: return .story
        case .researcher, .contentCreator: return .project
        case .siu: return .claim
        case .forensicAccountant: return .engagement
        case .genealogist: return .researchCase
        case .individual: return .ownFile
        case .investigator, .compliance: return .case
        }
    }

    /// Their own word for a case — the concept's stable English word (an identifier; screens show `ShellWords` phrases).
    public var caseWord: String {
        switch self {
        case .lawyer: return "matter"
        case .journalist: return "story"
        case .researcher, .contentCreator: return "project"
        case .siu: return "claim"
        case .forensicAccountant: return "engagement"
        case .genealogist: return "research case"
        case .individual: return "file"
        case .investigator, .compliance: return "case"
        }
    }

    /// What they usually hand over at the end — each a real export of the case (Case ▸ Your outputs).
    public var outputs: [WorkOutput] {
        switch self {
        case .investigator: return [.caseReport, .exhibitList, .custodyReport]
        case .siu: return [.caseReport, .siuReferral, .exhibitList, .custodyReport]
        case .lawyer: return [.caseReport, .exhibitList, .privilegeLog, .production]
        case .forensicAccountant: return [.caseReport, .forensicEngagement, .exhibitList]
        case .genealogist: return [.caseReport, .proofArgument, .exhibitList]
        case .compliance: return [.caseReport, .hrReport, .exhibitList, .caseLog]
        case .journalist: return [.caseReport, .claimTable, .factCheckMemo]
        case .researcher: return [.caseReport, .researchReview]
        case .individual: return [.caseReport, .disputeFile]
        case .contentCreator: return [.caseReport, .claimTable]
        }
    }

    /// The case report in their words.
    public var reportName: String { reportName(L10n.bundle) }

    /// The report's name; an export passes its own language's bundle (English until CS5 freezes the export language).
    public func reportName(_ b: Bundle) -> String {
        switch self {
        case .lawyer: return String(localized: "persona.lawyer.reportName", defaultValue: "Matter report", table: "Shell", bundle: b, comment: "Name of the case report for the profession lawyer.")
        case .journalist: return String(localized: "persona.journalist.reportName", defaultValue: "Story verification file", table: "Shell", bundle: b, comment: "Name of the case report for the profession journalist.")
        case .researcher, .contentCreator: return String(localized: "persona.researcher.reportName", defaultValue: "Research report", table: "Shell", bundle: b, comment: "Name of the case report for the profession researcher.")
        case .siu: return String(localized: "persona.siu.reportName", defaultValue: "Claim file report", table: "Shell", bundle: b, comment: "Name of the case report for the profession siu.")
        case .forensicAccountant: return String(localized: "persona.forensicAccountant.reportName", defaultValue: "Engagement report", table: "Shell", bundle: b, comment: "Name of the case report for the profession forensicAccountant.")
        case .compliance: return String(localized: "persona.compliance.reportName", defaultValue: "Investigation report", table: "Shell", bundle: b, comment: "Name of the case report for the profession compliance.")
        case .genealogist: return String(localized: "persona.genealogist.reportName", defaultValue: "Proof report", table: "Shell", bundle: b, comment: "Name of the case report for the profession genealogist.")
        case .individual: return String(localized: "persona.individual.reportName", defaultValue: "My file", table: "Shell", bundle: b, comment: "Name of the case report for the profession individual.")
        case .investigator: return String(localized: "persona.investigator.reportName", defaultValue: "Case file report", table: "Shell", bundle: b, comment: "Name of the case report for the profession investigator.")
        }
    }

    /// The reference numbers this profession files a case under (asked for in New case, printed in the report).
    public var referenceLabels: [String] {
        switch self {
        case .siu: return ["Claim number", "Policy number", "Date of loss", "Amount claimed"]
        case .lawyer: return ["Court or case number", "Client reference"]
        case .forensicAccountant: return ["Engagement reference", "Period examined"]
        case .individual: return ["Account, policy or tenancy reference", "Their reference"]
        case .compliance: return ["Complaint reference"]
        case .investigator, .journalist, .researcher, .genealogist, .contentCreator: return []
        }
    }

    /// The subject a new case of theirs starts with (they can choose another).
    public var defaultSubject: String {
        switch self {
        case .investigator: return "internal"
        case .lawyer: return "litigation"
        case .journalist: return "story"
        case .researcher: return "research"
        case .siu: return "insurance"
        case .forensicAccountant: return "financial"
        case .compliance: return "workplace"
        case .genealogist: return "lineage"
        case .individual: return "personal"
        case .contentCreator: return "story"
        }
    }

    /// Auto-fill also gives each case document an exhibit number — for every persona that hands over an exhibit list.
    public var autoFillNumbersExhibits: Bool { outputs.contains(.exhibitList) }
    /// Auto-fill looks for privilege wording and adds review tasks — legal work only (noise everywhere else).
    public var autoFillChecksPrivilege: Bool { self == .lawyer }

    /// Whether auto-fill imports the bank statements already in a case (persona walk 2026-12-07): work that follows money.
    public var autoFillImportsStatements: Bool {
        switch self {
        case .forensicAccountant, .siu, .investigator, .compliance, .lawyer, .individual: return true
        case .journalist, .researcher, .genealogist, .contentCreator: return false
        }
    }

    /// The Professional Jobs profession behind this persona.
    public var applicationID: ApplicationDefinitionID {
        switch self {
        case .investigator: return InvestigatorPersonaPackage.applicationID
        case .lawyer: return LawyerPersonaPackage.applicationID
        case .journalist: return JournalistPersonaPackage.applicationID
        case .researcher: return ResearcherPersonaPackage.applicationID
        case .siu: return SIUPersonaPackage.applicationID
        case .forensicAccountant: return ForensicAccountantPersonaPackage.applicationID
        case .compliance: return CompliancePersonaPackage.applicationID
        case .genealogist: return GenealogistPersonaPackage.applicationID
        case .individual: return IndividualPersonaPackage.applicationID
        case .contentCreator: return ContentCreatorPersonaPackage.applicationID
        }
    }

    /// The sidebar focus the older setting used (legal, investigation, journalism, research, general).
    public var sidebarFocus: String {
        switch self {
        case .lawyer: return "legal"
        case .investigator, .siu, .compliance, .forensicAccountant: return "investigation"
        case .journalist: return "journalism"
        case .researcher, .genealogist: return "research"
        case .individual, .contentCreator: return "general"
        }
    }

    public init?(applicationID: ApplicationDefinitionID) {
        guard let p = Self.allCases.first(where: { $0.applicationID == applicationID }) else { return nil }
        self = p
    }

    /// The persona an older sidebar focus most likely meant.
    public init?(sidebarFocus: String) {
        switch sidebarFocus {
        case "legal": self = .lawyer
        case "investigation": self = .investigator
        case "journalism": self = .journalist
        case "research": self = .researcher
        case "general": self = .individual
        default: return nil
        }
    }
}

/// The case's exports a persona hands over (all existing exports of the case file).
public nonisolated enum WorkOutput: String, CaseIterable, Sendable {
    case caseReport, exhibitList, custodyReport, caseLog, privilegeLog, claimTable
    /// The specialist screens, opened with this case (their next new draft fills from it).
    case siuReferral, hrReport, production, forensicEngagement, proofArgument, factCheckMemo, researchReview, disputeFile
    public func label(for persona: WorkPersona) -> String {
        switch self {
        case .caseReport: return persona.reportName + " (PDF)"
        case .exhibitList: return "Exhibit list"
        case .custodyReport: return "Custody report"
        case .caseLog: return "Case log"
        case .privilegeLog: return "Privilege log"
        case .claimTable: return "Claim table"
        case .siuReferral: return "SIU referral"
        case .hrReport: return "HR investigation report"
        case .production: return "Production set (Bates numbers)"
        case .forensicEngagement: return "Forensic engagement report"
        case .proofArgument: return "Proof argument"
        case .factCheckMemo: return "Fact-check memo"
        case .researchReview: return "Research review"
        case .disputeFile: return "Dispute file"
        }
    }
}

public nonisolated enum WorkProfile {
    public static let personaKey = "kalsmritikosh.profile.persona"
    public static let subjectKey = "kalsmritikosh.profile.subject"
    // The older settings, still read by the screens that predate this one.
    static let focusKey = "kalsmritikosh.persona"
    static let professionKey = "kalsmritikosh.investigationPersona"
    static let jobsProfessionKey = "kalsmritikosh.jobs.lastPersona"

    /// The personas offered (the content-creator persona only while its module is on).
    public static func offered(contentCreator: Bool) -> [WorkPersona] {
        WorkPersona.allCases.filter { $0 != .contentCreator || contentCreator }
    }

    /// The chosen persona: the new setting, else what the older settings said (profession first, then the sidebar focus).
    public static func persona(_ d: UserDefaults = .standard) -> WorkPersona? {
        if let raw = d.string(forKey: personaKey), let p = WorkPersona(rawValue: raw) { return p }
        for key in [professionKey, jobsProfessionKey] {
            if let raw = d.string(forKey: key), let p = WorkPersona(applicationID: ApplicationDefinitionID(rawValue: raw)) { return p }
        }
        return d.string(forKey: focusKey).flatMap(WorkPersona.init(sidebarFocus:))
    }

    /// The chosen subject (a case template id), else the persona's usual one.
    public static func subject(_ d: UserDefaults = .standard) -> String? {
        if let raw = d.string(forKey: subjectKey), CaseTemplate.template(id: raw) != nil { return raw }
        return persona(d)?.defaultSubject
    }

    /// Choose the persona and subject: writes the new settings and the older ones every screen reads.
    public static func choose(persona: WorkPersona, subject: String?, _ d: UserDefaults = .standard) {
        d.set(persona.rawValue, forKey: personaKey)
        if let subject, CaseTemplate.template(id: subject) != nil { d.set(subject, forKey: subjectKey) } else { d.removeObject(forKey: subjectKey) }
        d.set(persona.sidebarFocus, forKey: focusKey)
        d.set(persona.applicationID.rawValue, forKey: professionKey)
        d.set(persona.applicationID.rawValue, forKey: jobsProfessionKey)
    }

    /// The persona a case works under. CS2 (owner 2026-12-10): the case's own professional context, resolved by case id
    /// from the ledger (CaseContextBook), is the authority — a case recorded before contexts were kept follows its documented
    /// suggestion, else neutral words. Only while the case's context has not been read yet (the moment a window opens) does
    /// the older path answer: the profession remembered for the case, else the person's — compatibility, never authority.
    public static func persona(forCase caseID: UUID, _ d: UserDefaults = .standard) -> WorkPersona? {
        if let resolved = CaseContextBook.shared.resolution(for: caseID) { return resolved.persona }
        if let map = AppDefaults.store.dictionary(forKey: "kalsmritikosh.matterPersona") as? [String: String], let raw = map[caseID.uuidString],
           let p = WorkPersona(applicationID: ApplicationDefinitionID(rawValue: raw)) { return p }
        return persona(d)
    }
}

/// Owner 2026-12-07 ("each persona … a very known environment"): the words a case uses for its persona — what an issue is
/// called and what its outcomes are called, how the report is headed, whether it carries an investigator's declaration
/// and an internal appendix. The records are the same for everyone; only the words change. nil persona = the investigator
/// wording the app always had.
/// Owner 2026-12-07 ("each persona … a very known environment"): the words a case uses for its persona — what an issue is
/// called and what its outcomes are called, how the report is headed, whether it carries an investigator's declaration
/// and an internal appendix. The records are the same for everyone; only the words change. nil persona = the investigator
/// wording the app always had.
///
/// CS3 (owner 2026-12-10): each word is a complete translated phrase of a stable concept (`issue.<concept>.<field>`, Shell
/// table) — no article is added and no capital letter derived in code. Screens use the interface language; an export
/// passes its own language's bundle (`L10n.englishBundle` until CS5 freezes the export language). Two languages are equal
/// when they speak for the same concept, whatever the interface language.
public nonisolated struct PersonaLanguage: Sendable, Equatable {
    /// The stable concept ("investigation", "lawyer", "journalist", …).
    public let concept: String
    /// One issue / several ("allegation" / "allegations", "claim" / "claims"…).
    public let issue: String
    public let issues: String
    /// "an allegation", "a claim", "an issue".
    public let anIssue: String
    /// "Allegations", "Claims".
    public let issuesTitle: String
    /// The outcome labels for pending, substantiated, unsubstantiated, inconclusive, withdrawn.
    public let outcomes: [AllegationDisposition: String]
    /// The person who brought the matter ("Complainant", "Referred by", "Client" …); nil: no intake section in the report.
    public let broughtBy: String?
    /// The report's findings heading.
    public let findingsHeading: String
    /// The closing statement's heading; nil: no declaration (a person's own file needs none).
    public let declarationHeading: String?
    /// The internal working file (preservation, conflict checks, retention, the case log) after the report.
    public let internalAppendix: Bool
    /// The case tabs' names for the plan and people sections.
    public let planTab: String
    public let peopleTab: String
    let bundle: Bundle

    public func outcome(_ d: AllegationDisposition) -> String { outcomes[d] ?? d.label }

    public static func == (a: PersonaLanguage, b: PersonaLanguage) -> Bool { a.concept == b.concept }

    static func outcomes(_ pending: String, _ yes: String, _ no: String, _ unclear: String, _ withdrawn: String) -> [AllegationDisposition: String] {
        [.pending: pending, .substantiated: yes, .unsubstantiated: no, .inconclusive: unclear, .withdrawn: withdrawn]
    }

    /// The investigator's words (in the interface language).
    public static var investigation: PersonaLanguage { concept("investigation", L10n.bundle) }

    /// The concept a persona's case words follow.
    public static func conceptID(_ persona: WorkPersona?) -> String {
        switch persona {
        case .lawyer?: return "lawyer"
        case .journalist?, .contentCreator?: return "journalist"
        case .siu?: return "siu"
        case .researcher?: return "researcher"
        case .genealogist?: return "genealogist"
        case .individual?: return "individual"
        case .forensicAccountant?: return "forensicAccountant"
        case .investigator?, .compliance?, nil: return "investigation"
        }
    }

    public static func `for`(_ persona: WorkPersona?) -> PersonaLanguage { concept(conceptID(persona), L10n.bundle) }

    /// The words in a given bundle (an export passes its language's; `L10n.englishBundle` until CS5).
    public static func `for`(_ persona: WorkPersona?, bundle b: Bundle) -> PersonaLanguage { concept(conceptID(persona), b) }

    static func concept(_ id: String, _ b: Bundle) -> PersonaLanguage {
        switch id {
        case "lawyer":
            return PersonaLanguage(concept: "lawyer", issue: String(localized: "issue.lawyer.one", defaultValue: "issue", table: "Shell", bundle: b, comment: "One issue, used inside a sentence (lawyer)."),
                                   issues: String(localized: "issue.lawyer.many", defaultValue: "issues", table: "Shell", bundle: b, comment: "Several issues, used inside a sentence (lawyer)."),
                                   anIssue: String(localized: "issue.lawyer.indefinite", defaultValue: "an issue", table: "Shell", bundle: b, comment: "One issue with its indefinite article (lawyer)."),
                                   issuesTitle: String(localized: "issue.lawyer.title", defaultValue: "Issues", table: "Shell", bundle: b, comment: "Section heading listing the issues (lawyer)."),
                                   outcomes: outcomes(String(localized: "issue.lawyer.outcome.pending", defaultValue: "Open", table: "Shell", bundle: b, comment: "Outcome label (pending) of one issue (lawyer)."), String(localized: "issue.lawyer.outcome.substantiated", defaultValue: "Proven", table: "Shell", bundle: b, comment: "Outcome label (substantiated) of one issue (lawyer)."), String(localized: "issue.lawyer.outcome.unsubstantiated", defaultValue: "Not proven", table: "Shell", bundle: b, comment: "Outcome label (unsubstantiated) of one issue (lawyer)."), String(localized: "issue.lawyer.outcome.inconclusive", defaultValue: "Not decided", table: "Shell", bundle: b, comment: "Outcome label (inconclusive) of one issue (lawyer)."), String(localized: "issue.lawyer.outcome.withdrawn", defaultValue: "Withdrawn", table: "Shell", bundle: b, comment: "Outcome label (withdrawn) of one issue (lawyer).")),
                                   broughtBy: String(localized: "issue.lawyer.broughtBy", defaultValue: "Client", table: "Shell", bundle: b, comment: "Report intake line: who brought the work (lawyer)."), findingsHeading: String(localized: "issue.lawyer.findings", defaultValue: "Issues and findings", table: "Shell", bundle: b, comment: "Report heading of the findings (lawyer)."),
                                   declarationHeading: String(localized: "issue.lawyer.declaration", defaultValue: "Prepared by", table: "Shell", bundle: b, comment: "Heading of the closing statement (lawyer)."), internalAppendix: true,
                                   planTab: String(localized: "issue.lawyer.planTab", defaultValue: "Plan & issues", table: "Shell", bundle: b, comment: "Case tab name for the plan and the issues (lawyer)."),
                                   peopleTab: String(localized: "issue.lawyer.peopleTab", defaultValue: "People & witnesses", table: "Shell", bundle: b, comment: "Case tab name for people (lawyer)."), bundle: b)
        case "journalist":
            return PersonaLanguage(concept: "journalist", issue: String(localized: "issue.journalist.one", defaultValue: "claim", table: "Shell", bundle: b, comment: "One claim, used inside a sentence (journalist)."),
                                   issues: String(localized: "issue.journalist.many", defaultValue: "claims", table: "Shell", bundle: b, comment: "Several claims, used inside a sentence (journalist)."),
                                   anIssue: String(localized: "issue.journalist.indefinite", defaultValue: "a claim", table: "Shell", bundle: b, comment: "One claim with its indefinite article (journalist)."),
                                   issuesTitle: String(localized: "issue.journalist.title", defaultValue: "Claims", table: "Shell", bundle: b, comment: "Section heading listing the claims (journalist)."),
                                   outcomes: outcomes(String(localized: "issue.journalist.outcome.pending", defaultValue: "To check", table: "Shell", bundle: b, comment: "Outcome label (pending) of one claim (journalist)."), String(localized: "issue.journalist.outcome.substantiated", defaultValue: "Verified", table: "Shell", bundle: b, comment: "Outcome label (substantiated) of one claim (journalist)."), String(localized: "issue.journalist.outcome.unsubstantiated", defaultValue: "False", table: "Shell", bundle: b, comment: "Outcome label (unsubstantiated) of one claim (journalist)."), String(localized: "issue.journalist.outcome.inconclusive", defaultValue: "Unverifiable", table: "Shell", bundle: b, comment: "Outcome label (inconclusive) of one claim (journalist)."), String(localized: "issue.journalist.outcome.withdrawn", defaultValue: "Dropped", table: "Shell", bundle: b, comment: "Outcome label (withdrawn) of one claim (journalist).")),
                                   broughtBy: String(localized: "issue.journalist.broughtBy", defaultValue: "Tip from", table: "Shell", bundle: b, comment: "Report intake line: who brought the work (journalist)."), findingsHeading: String(localized: "issue.journalist.findings", defaultValue: "Claims and verdicts", table: "Shell", bundle: b, comment: "Report heading of the findings (journalist)."),
                                   declarationHeading: String(localized: "issue.journalist.declaration", defaultValue: "Checked by", table: "Shell", bundle: b, comment: "Heading of the closing statement (journalist)."), internalAppendix: false,
                                   planTab: String(localized: "issue.journalist.planTab", defaultValue: "Plan & claims", table: "Shell", bundle: b, comment: "Case tab name for the plan and the claims (journalist)."),
                                   peopleTab: String(localized: "issue.journalist.peopleTab", defaultValue: "People & sources", table: "Shell", bundle: b, comment: "Case tab name for people (journalist)."), bundle: b)
        case "siu":
            return PersonaLanguage(concept: "siu", issue: String(localized: "issue.siu.one", defaultValue: "red flag", table: "Shell", bundle: b, comment: "One red flag, used inside a sentence (siu)."),
                                   issues: String(localized: "issue.siu.many", defaultValue: "red flags", table: "Shell", bundle: b, comment: "Several red flags, used inside a sentence (siu)."),
                                   anIssue: String(localized: "issue.siu.indefinite", defaultValue: "a red flag", table: "Shell", bundle: b, comment: "One red flag with its indefinite article (siu)."),
                                   issuesTitle: String(localized: "issue.siu.title", defaultValue: "Red flags", table: "Shell", bundle: b, comment: "Section heading listing the red flags (siu)."),
                                   outcomes: outcomes(String(localized: "issue.siu.outcome.pending", defaultValue: "Open", table: "Shell", bundle: b, comment: "Outcome label (pending) of one red flag (siu)."), String(localized: "issue.siu.outcome.substantiated", defaultValue: "Confirmed", table: "Shell", bundle: b, comment: "Outcome label (substantiated) of one red flag (siu)."), String(localized: "issue.siu.outcome.unsubstantiated", defaultValue: "Not confirmed", table: "Shell", bundle: b, comment: "Outcome label (unsubstantiated) of one red flag (siu)."), String(localized: "issue.siu.outcome.inconclusive", defaultValue: "Inconclusive", table: "Shell", bundle: b, comment: "Outcome label (inconclusive) of one red flag (siu)."), String(localized: "issue.siu.outcome.withdrawn", defaultValue: "Withdrawn", table: "Shell", bundle: b, comment: "Outcome label (withdrawn) of one red flag (siu).")),
                                   broughtBy: String(localized: "issue.siu.broughtBy", defaultValue: "Referred by", table: "Shell", bundle: b, comment: "Report intake line: who brought the work (siu)."), findingsHeading: String(localized: "issue.siu.findings", defaultValue: "Red flags and findings", table: "Shell", bundle: b, comment: "Report heading of the findings (siu)."),
                                   declarationHeading: String(localized: "issue.siu.declaration", defaultValue: "Investigator's declaration", table: "Shell", bundle: b, comment: "Heading of the closing statement (siu)."), internalAppendix: true,
                                   planTab: String(localized: "issue.siu.planTab", defaultValue: "Plan & red flags", table: "Shell", bundle: b, comment: "Case tab name for the plan and the red flags (siu)."),
                                   peopleTab: String(localized: "issue.siu.peopleTab", defaultValue: "People & statements", table: "Shell", bundle: b, comment: "Case tab name for people (siu)."), bundle: b)
        case "researcher":
            return PersonaLanguage(concept: "researcher", issue: String(localized: "issue.researcher.one", defaultValue: "concern", table: "Shell", bundle: b, comment: "One concern, used inside a sentence (researcher)."),
                                   issues: String(localized: "issue.researcher.many", defaultValue: "concerns", table: "Shell", bundle: b, comment: "Several concerns, used inside a sentence (researcher)."),
                                   anIssue: String(localized: "issue.researcher.indefinite", defaultValue: "a concern", table: "Shell", bundle: b, comment: "One concern with its indefinite article (researcher)."),
                                   issuesTitle: String(localized: "issue.researcher.title", defaultValue: "Concerns", table: "Shell", bundle: b, comment: "Section heading listing the concerns (researcher)."),
                                   outcomes: outcomes(String(localized: "issue.researcher.outcome.pending", defaultValue: "Open", table: "Shell", bundle: b, comment: "Outcome label (pending) of one concern (researcher)."), String(localized: "issue.researcher.outcome.substantiated", defaultValue: "Supported", table: "Shell", bundle: b, comment: "Outcome label (substantiated) of one concern (researcher)."), String(localized: "issue.researcher.outcome.unsubstantiated", defaultValue: "Not supported", table: "Shell", bundle: b, comment: "Outcome label (unsubstantiated) of one concern (researcher)."), String(localized: "issue.researcher.outcome.inconclusive", defaultValue: "Inconclusive", table: "Shell", bundle: b, comment: "Outcome label (inconclusive) of one concern (researcher)."), String(localized: "issue.researcher.outcome.withdrawn", defaultValue: "Withdrawn", table: "Shell", bundle: b, comment: "Outcome label (withdrawn) of one concern (researcher).")),
                                   broughtBy: String(localized: "issue.researcher.broughtBy", defaultValue: "Raised by", table: "Shell", bundle: b, comment: "Report intake line: who brought the work (researcher)."), findingsHeading: String(localized: "issue.researcher.findings", defaultValue: "Concerns and findings", table: "Shell", bundle: b, comment: "Report heading of the findings (researcher)."),
                                   declarationHeading: String(localized: "issue.researcher.declaration", defaultValue: "Prepared by", table: "Shell", bundle: b, comment: "Heading of the closing statement (researcher)."), internalAppendix: true,
                                   planTab: String(localized: "issue.researcher.planTab", defaultValue: "Plan & concerns", table: "Shell", bundle: b, comment: "Case tab name for the plan and the concerns (researcher)."),
                                   peopleTab: String(localized: "issue.researcher.peopleTab", defaultValue: "People & interviews", table: "Shell", bundle: b, comment: "Case tab name for people (researcher)."), bundle: b)
        case "genealogist":
            return PersonaLanguage(concept: "genealogist", issue: String(localized: "issue.genealogist.one", defaultValue: "research question", table: "Shell", bundle: b, comment: "One research question, used inside a sentence (genealogist)."),
                                   issues: String(localized: "issue.genealogist.many", defaultValue: "research questions", table: "Shell", bundle: b, comment: "Several research questions, used inside a sentence (genealogist)."),
                                   anIssue: String(localized: "issue.genealogist.indefinite", defaultValue: "a research question", table: "Shell", bundle: b, comment: "One research question with its indefinite article (genealogist)."),
                                   issuesTitle: String(localized: "issue.genealogist.title", defaultValue: "Research questions", table: "Shell", bundle: b, comment: "Section heading listing the research questions (genealogist)."),
                                   outcomes: outcomes(String(localized: "issue.genealogist.outcome.pending", defaultValue: "Open", table: "Shell", bundle: b, comment: "Outcome label (pending) of one research question (genealogist)."), String(localized: "issue.genealogist.outcome.substantiated", defaultValue: "Proven", table: "Shell", bundle: b, comment: "Outcome label (substantiated) of one research question (genealogist)."), String(localized: "issue.genealogist.outcome.unsubstantiated", defaultValue: "Disproven", table: "Shell", bundle: b, comment: "Outcome label (unsubstantiated) of one research question (genealogist)."), String(localized: "issue.genealogist.outcome.inconclusive", defaultValue: "Not proven", table: "Shell", bundle: b, comment: "Outcome label (inconclusive) of one research question (genealogist)."), String(localized: "issue.genealogist.outcome.withdrawn", defaultValue: "Withdrawn", table: "Shell", bundle: b, comment: "Outcome label (withdrawn) of one research question (genealogist).")),
                                   broughtBy: String(localized: "issue.genealogist.broughtBy", defaultValue: "Client", table: "Shell", bundle: b, comment: "Report intake line: who brought the work (genealogist)."), findingsHeading: String(localized: "issue.genealogist.findings", defaultValue: "Research questions and conclusions", table: "Shell", bundle: b, comment: "Report heading of the findings (genealogist)."),
                                   declarationHeading: String(localized: "issue.genealogist.declaration", defaultValue: "Researcher's statement", table: "Shell", bundle: b, comment: "Heading of the closing statement (genealogist)."), internalAppendix: false,
                                   planTab: String(localized: "issue.genealogist.planTab", defaultValue: "Plan & questions", table: "Shell", bundle: b, comment: "Case tab name for the plan and the research questions (genealogist)."),
                                   peopleTab: String(localized: "issue.genealogist.peopleTab", defaultValue: "People & relationships", table: "Shell", bundle: b, comment: "Case tab name for people (genealogist)."), bundle: b)
        case "individual":
            return PersonaLanguage(concept: "individual", issue: String(localized: "issue.individual.one", defaultValue: "point", table: "Shell", bundle: b, comment: "One point, used inside a sentence (individual)."),
                                   issues: String(localized: "issue.individual.many", defaultValue: "points", table: "Shell", bundle: b, comment: "Several points, used inside a sentence (individual)."),
                                   anIssue: String(localized: "issue.individual.indefinite", defaultValue: "a point", table: "Shell", bundle: b, comment: "One point with its indefinite article (individual)."),
                                   issuesTitle: String(localized: "issue.individual.title", defaultValue: "Points", table: "Shell", bundle: b, comment: "Section heading listing the points (individual)."),
                                   outcomes: outcomes(String(localized: "issue.individual.outcome.pending", defaultValue: "Open", table: "Shell", bundle: b, comment: "Outcome label (pending) of one point (individual)."), String(localized: "issue.individual.outcome.substantiated", defaultValue: "Shown", table: "Shell", bundle: b, comment: "Outcome label (substantiated) of one point (individual)."), String(localized: "issue.individual.outcome.unsubstantiated", defaultValue: "Not shown", table: "Shell", bundle: b, comment: "Outcome label (unsubstantiated) of one point (individual)."), String(localized: "issue.individual.outcome.inconclusive", defaultValue: "Unclear", table: "Shell", bundle: b, comment: "Outcome label (inconclusive) of one point (individual)."), String(localized: "issue.individual.outcome.withdrawn", defaultValue: "Dropped", table: "Shell", bundle: b, comment: "Outcome label (withdrawn) of one point (individual).")),
                                   broughtBy: nil, findingsHeading: String(localized: "issue.individual.findings", defaultValue: "What I say happened, and the proof", table: "Shell", bundle: b, comment: "Report heading of the findings (individual)."),
                                   declarationHeading: nil, internalAppendix: false,
                                   planTab: String(localized: "issue.individual.planTab", defaultValue: "Plan & points", table: "Shell", bundle: b, comment: "Case tab name for the plan and the points (individual)."),
                                   peopleTab: String(localized: "issue.individual.peopleTab", defaultValue: "People & contacts", table: "Shell", bundle: b, comment: "Case tab name for people (individual)."), bundle: b)
        case "forensicAccountant":
            return PersonaLanguage(concept: "forensicAccountant", issue: String(localized: "issue.forensicAccountant.one", defaultValue: "question", table: "Shell", bundle: b, comment: "One question, used inside a sentence (forensicAccountant)."),
                                   issues: String(localized: "issue.forensicAccountant.many", defaultValue: "questions", table: "Shell", bundle: b, comment: "Several questions, used inside a sentence (forensicAccountant)."),
                                   anIssue: String(localized: "issue.forensicAccountant.indefinite", defaultValue: "a question", table: "Shell", bundle: b, comment: "One question with its indefinite article (forensicAccountant)."),
                                   issuesTitle: String(localized: "issue.forensicAccountant.title", defaultValue: "Questions", table: "Shell", bundle: b, comment: "Section heading listing the questions (forensicAccountant)."),
                                   outcomes: outcomes(String(localized: "issue.forensicAccountant.outcome.pending", defaultValue: "Open", table: "Shell", bundle: b, comment: "Outcome label (pending) of one question (forensicAccountant)."), String(localized: "issue.forensicAccountant.outcome.substantiated", defaultValue: "Established", table: "Shell", bundle: b, comment: "Outcome label (substantiated) of one question (forensicAccountant)."), String(localized: "issue.forensicAccountant.outcome.unsubstantiated", defaultValue: "Not established", table: "Shell", bundle: b, comment: "Outcome label (unsubstantiated) of one question (forensicAccountant)."), String(localized: "issue.forensicAccountant.outcome.inconclusive", defaultValue: "Inconclusive", table: "Shell", bundle: b, comment: "Outcome label (inconclusive) of one question (forensicAccountant)."), String(localized: "issue.forensicAccountant.outcome.withdrawn", defaultValue: "Withdrawn", table: "Shell", bundle: b, comment: "Outcome label (withdrawn) of one question (forensicAccountant).")),
                                   broughtBy: String(localized: "issue.forensicAccountant.broughtBy", defaultValue: "Instructed by", table: "Shell", bundle: b, comment: "Report intake line: who brought the work (forensicAccountant)."), findingsHeading: String(localized: "issue.forensicAccountant.findings", defaultValue: "Questions and findings", table: "Shell", bundle: b, comment: "Report heading of the findings (forensicAccountant)."),
                                   declarationHeading: String(localized: "issue.forensicAccountant.declaration", defaultValue: "Prepared by", table: "Shell", bundle: b, comment: "Heading of the closing statement (forensicAccountant)."), internalAppendix: true,
                                   planTab: String(localized: "issue.forensicAccountant.planTab", defaultValue: "Plan & questions", table: "Shell", bundle: b, comment: "Case tab name for the plan and the questions (forensicAccountant)."),
                                   peopleTab: String(localized: "issue.forensicAccountant.peopleTab", defaultValue: "People & counterparties", table: "Shell", bundle: b, comment: "Case tab name for people (forensicAccountant)."), bundle: b)
        default:
            return PersonaLanguage(concept: "investigation", issue: String(localized: "issue.investigation.one", defaultValue: "allegation", table: "Shell", bundle: b, comment: "One allegation, used inside a sentence (investigation)."),
                                   issues: String(localized: "issue.investigation.many", defaultValue: "allegations", table: "Shell", bundle: b, comment: "Several allegations, used inside a sentence (investigation)."),
                                   anIssue: String(localized: "issue.investigation.indefinite", defaultValue: "an allegation", table: "Shell", bundle: b, comment: "One allegation with its indefinite article (investigation)."),
                                   issuesTitle: String(localized: "issue.investigation.title", defaultValue: "Allegations", table: "Shell", bundle: b, comment: "Section heading listing the allegations (investigation)."),
                                   outcomes: outcomes(String(localized: "issue.investigation.outcome.pending", defaultValue: "Pending", table: "Shell", bundle: b, comment: "Outcome label (pending) of one allegation (investigation)."), String(localized: "issue.investigation.outcome.substantiated", defaultValue: "Substantiated", table: "Shell", bundle: b, comment: "Outcome label (substantiated) of one allegation (investigation)."), String(localized: "issue.investigation.outcome.unsubstantiated", defaultValue: "Unsubstantiated", table: "Shell", bundle: b, comment: "Outcome label (unsubstantiated) of one allegation (investigation)."), String(localized: "issue.investigation.outcome.inconclusive", defaultValue: "Inconclusive", table: "Shell", bundle: b, comment: "Outcome label (inconclusive) of one allegation (investigation)."), String(localized: "issue.investigation.outcome.withdrawn", defaultValue: "Withdrawn", table: "Shell", bundle: b, comment: "Outcome label (withdrawn) of one allegation (investigation).")),
                                   broughtBy: String(localized: "issue.investigation.broughtBy", defaultValue: "Complainant", table: "Shell", bundle: b, comment: "Report intake line: who brought the work (investigation)."), findingsHeading: String(localized: "issue.investigation.findings", defaultValue: "Allegations and findings", table: "Shell", bundle: b, comment: "Report heading of the findings (investigation)."),
                                   declarationHeading: String(localized: "issue.investigation.declaration", defaultValue: "Investigator's declaration", table: "Shell", bundle: b, comment: "Heading of the closing statement (investigation)."), internalAppendix: true,
                                   planTab: String(localized: "issue.investigation.planTab", defaultValue: "Plan & allegations", table: "Shell", bundle: b, comment: "Case tab name for the plan and the allegations (investigation)."),
                                   peopleTab: String(localized: "issue.investigation.peopleTab", defaultValue: "People & interviews", table: "Shell", bundle: b, comment: "Case tab name for people (investigation)."), bundle: b)
        }
    }
}
