//
//  CaseNoun.swift
//  Kalsmritikosh
//
//  CS3 (owner instructions 2026-12-10, Deep Engineering §3): what a profession calls one case is a stable CONCEPT, not an
//  English word to be inflected. Every phrase the shell builds from it ("Open matter", "Resume a matter", the sidebar's
//  plural, the palette's search aliases, the table column, the spoken VoiceOver label…) is its own complete, translated
//  phrase in the `Shell` string table (`Localization/Shell.xcstrings`), keyed `noun.<concept>.<phrase>`. No code tests
//  whether a word equals "case", adds "a"/"an", appends "s" or cuts "Resume " off a label any more.
//
//  The concept IDs are stable (glossary: docs/localization/glossary.json). A persona maps to one concept
//  (`WorkPersona.caseNoun`); investigators and compliance both work on a "case".
//

import Foundation

/// The concept behind a profession's word for one case.
public nonisolated enum CaseNoun: String, CaseIterable, Sendable {
    case `case`, matter, story, project, claim, engagement, researchCase, ownFile

    /// The concept's stable English word (identifiers, logs, tests and English help personalisation; never shown in
    /// another language).
    public var conceptWord: String {
        switch self {
        case .case: return "case"
        case .matter: return "matter"
        case .story: return "story"
        case .project: return "project"
        case .claim: return "claim"
        case .engagement: return "engagement"
        case .researchCase: return "research case"
        case .ownFile: return "file"
        }
    }

    /// The glossary/concept ID ("noun.matter").
    public var conceptID: String { "noun.\(rawValue)" }

    // MARK: Phrases (each one complete; `b` is the bundle the words come from — L10n.bundle in the app)

    /// The list's first column ("Case", "Matter", "My file").
    public func column(_ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.column", defaultValue: "Case", table: "Shell", bundle: b, comment: "Table column heading: one case (investigator, compliance).")
        case .matter: return String(localized: "noun.matter.column", defaultValue: "Matter", table: "Shell", bundle: b, comment: "Table column heading: one legal matter.")
        case .story: return String(localized: "noun.story.column", defaultValue: "Story", table: "Shell", bundle: b, comment: "Table column heading: one news story being checked.")
        case .project: return String(localized: "noun.project.column", defaultValue: "Project", table: "Shell", bundle: b, comment: "Table column heading: one research project.")
        case .claim: return String(localized: "noun.claim.column", defaultValue: "Claim", table: "Shell", bundle: b, comment: "Table column heading: one insurance claim under review.")
        case .engagement: return String(localized: "noun.engagement.column", defaultValue: "Engagement", table: "Shell", bundle: b, comment: "Table column heading: one forensic accounting engagement.")
        case .researchCase: return String(localized: "noun.researchCase.column", defaultValue: "Research case", table: "Shell", bundle: b, comment: "Table column heading: one genealogy research case.")
        case .ownFile: return String(localized: "noun.ownFile.column", defaultValue: "My file", table: "Shell", bundle: b, comment: "Table column heading: one of a private person's own files (their dispute, refund…).")
        }
    }

    /// The sidebar's and the list's name for all of them ("Cases", "Matters", "My files").
    public func plural(_ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.plural", defaultValue: "Cases", table: "Shell", bundle: b, comment: "Sidebar item and list title: all cases.")
        case .matter: return String(localized: "noun.matter.plural", defaultValue: "Matters", table: "Shell", bundle: b, comment: "Sidebar item and list title: all legal matters.")
        case .story: return String(localized: "noun.story.plural", defaultValue: "Stories", table: "Shell", bundle: b, comment: "Sidebar item and list title: all news stories being checked.")
        case .project: return String(localized: "noun.project.plural", defaultValue: "Projects", table: "Shell", bundle: b, comment: "Sidebar item and list title: all research projects.")
        case .claim: return String(localized: "noun.claim.plural", defaultValue: "Claims", table: "Shell", bundle: b, comment: "Sidebar item and list title: all insurance claims under review.")
        case .engagement: return String(localized: "noun.engagement.plural", defaultValue: "Engagements", table: "Shell", bundle: b, comment: "Sidebar item and list title: all forensic accounting engagements.")
        case .researchCase: return String(localized: "noun.researchCase.plural", defaultValue: "Research cases", table: "Shell", bundle: b, comment: "Sidebar item and list title: all genealogy research cases.")
        case .ownFile: return String(localized: "noun.ownFile.plural", defaultValue: "My files", table: "Shell", bundle: b, comment: "Sidebar item and list title: a private person's own files.")
        }
    }

    /// The New button ("New matter…").
    public func newLabel(_ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.new", defaultValue: "New case…", table: "Shell", bundle: b, comment: "Button that opens the New case sheet.")
        case .matter: return String(localized: "noun.matter.new", defaultValue: "New matter…", table: "Shell", bundle: b, comment: "Button that opens the New matter sheet (lawyer).")
        case .story: return String(localized: "noun.story.new", defaultValue: "New story…", table: "Shell", bundle: b, comment: "Button that opens the New story sheet (journalist).")
        case .project: return String(localized: "noun.project.new", defaultValue: "New project…", table: "Shell", bundle: b, comment: "Button that opens the New project sheet (researcher).")
        case .claim: return String(localized: "noun.claim.new", defaultValue: "New claim…", table: "Shell", bundle: b, comment: "Button that opens the New claim sheet (insurance SIU).")
        case .engagement: return String(localized: "noun.engagement.new", defaultValue: "New engagement…", table: "Shell", bundle: b, comment: "Button that opens the New engagement sheet (forensic accountant).")
        case .researchCase: return String(localized: "noun.researchCase.new", defaultValue: "New research case…", table: "Shell", bundle: b, comment: "Button that opens the New research case sheet (genealogist).")
        case .ownFile: return String(localized: "noun.ownFile.new", defaultValue: "New file…", table: "Shell", bundle: b, comment: "Button that opens the New file sheet (a private person's own file).")
        }
    }

    /// Opening one ("Open matter").
    public func openLabel(_ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.open", defaultValue: "Open case", table: "Shell", bundle: b, comment: "Command: open the selected case.")
        case .matter: return String(localized: "noun.matter.open", defaultValue: "Open matter", table: "Shell", bundle: b, comment: "Command: open the selected matter.")
        case .story: return String(localized: "noun.story.open", defaultValue: "Open story", table: "Shell", bundle: b, comment: "Command: open the selected story.")
        case .project: return String(localized: "noun.project.open", defaultValue: "Open project", table: "Shell", bundle: b, comment: "Command: open the selected project.")
        case .claim: return String(localized: "noun.claim.open", defaultValue: "Open claim", table: "Shell", bundle: b, comment: "Command: open the selected claim.")
        case .engagement: return String(localized: "noun.engagement.open", defaultValue: "Open engagement", table: "Shell", bundle: b, comment: "Command: open the selected engagement.")
        case .researchCase: return String(localized: "noun.researchCase.open", defaultValue: "Open research case", table: "Shell", bundle: b, comment: "Command: open the selected research case.")
        case .ownFile: return String(localized: "noun.ownFile.open", defaultValue: "Open my file", table: "Shell", bundle: b, comment: "Command: open the selected file of the person's own.")
        }
    }

    /// Home's second button ("Resume a matter").
    public func resumeLabel(_ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.resume", defaultValue: "Resume a case", table: "Shell", bundle: b, comment: "Home button: go back to a case you were working on.")
        case .matter: return String(localized: "noun.matter.resume", defaultValue: "Resume a matter", table: "Shell", bundle: b, comment: "Home button: go back to a matter.")
        case .story: return String(localized: "noun.story.resume", defaultValue: "Resume a story", table: "Shell", bundle: b, comment: "Home button: go back to a story.")
        case .project: return String(localized: "noun.project.resume", defaultValue: "Resume a project", table: "Shell", bundle: b, comment: "Home button: go back to a project.")
        case .claim: return String(localized: "noun.claim.resume", defaultValue: "Resume a claim", table: "Shell", bundle: b, comment: "Home button: go back to a claim.")
        case .engagement: return String(localized: "noun.engagement.resume", defaultValue: "Resume an engagement", table: "Shell", bundle: b, comment: "Home button: go back to an engagement.")
        case .researchCase: return String(localized: "noun.researchCase.resume", defaultValue: "Resume a research case", table: "Shell", bundle: b, comment: "Home button: go back to a research case.")
        case .ownFile: return String(localized: "noun.ownFile.resume", defaultValue: "Resume a file", table: "Shell", bundle: b, comment: "Home button: go back to one of your own files.")
        }
    }

    /// Home's first button ("Start a matter"; the investigator's is "Start an investigation", see ShellWords).
    public func startLabel(_ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.start", defaultValue: "Start a case", table: "Shell", bundle: b, comment: "Home button: start a new case.")
        case .matter: return String(localized: "noun.matter.start", defaultValue: "Start a matter", table: "Shell", bundle: b, comment: "Home button: start a new matter.")
        case .story: return String(localized: "noun.story.start", defaultValue: "Start a story", table: "Shell", bundle: b, comment: "Home button: start a new story.")
        case .project: return String(localized: "noun.project.start", defaultValue: "Start a project", table: "Shell", bundle: b, comment: "Home button: start a new project.")
        case .claim: return String(localized: "noun.claim.start", defaultValue: "Start a claim", table: "Shell", bundle: b, comment: "Home button: start reviewing a new claim.")
        case .engagement: return String(localized: "noun.engagement.start", defaultValue: "Start an engagement", table: "Shell", bundle: b, comment: "Home button: start a new engagement.")
        case .researchCase: return String(localized: "noun.researchCase.start", defaultValue: "Start a research case", table: "Shell", bundle: b, comment: "Home button: start a new research case.")
        case .ownFile: return String(localized: "noun.ownFile.start", defaultValue: "Start a file", table: "Shell", bundle: b, comment: "Home button: start a new file of your own.")
        }
    }

    /// The noun with its indefinite article, for use on its own ("a matter", "an engagement", "a file").
    public func indefinite(_ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.indefinite", defaultValue: "a case", table: "Shell", bundle: b, comment: "The word for one case with its indefinite article, used on its own.")
        case .matter: return String(localized: "noun.matter.indefinite", defaultValue: "a matter", table: "Shell", bundle: b, comment: "One legal matter with its indefinite article.")
        case .story: return String(localized: "noun.story.indefinite", defaultValue: "a story", table: "Shell", bundle: b, comment: "One news story with its indefinite article.")
        case .project: return String(localized: "noun.project.indefinite", defaultValue: "a project", table: "Shell", bundle: b, comment: "One research project with its indefinite article.")
        case .claim: return String(localized: "noun.claim.indefinite", defaultValue: "a claim", table: "Shell", bundle: b, comment: "One insurance claim with its indefinite article.")
        case .engagement: return String(localized: "noun.engagement.indefinite", defaultValue: "an engagement", table: "Shell", bundle: b, comment: "One engagement with its indefinite article.")
        case .researchCase: return String(localized: "noun.researchCase.indefinite", defaultValue: "a research case", table: "Shell", bundle: b, comment: "One genealogy research case with its indefinite article.")
        case .ownFile: return String(localized: "noun.ownFile.indefinite", defaultValue: "a file", table: "Shell", bundle: b, comment: "One file of a private person's own, with its indefinite article.")
        }
    }

    /// "this matter", "my file" (used on its own, e.g. in a hover card).
    public func this(_ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.this", defaultValue: "this case", table: "Shell", bundle: b, comment: "Refers to the open case, used on its own.")
        case .matter: return String(localized: "noun.matter.this", defaultValue: "this matter", table: "Shell", bundle: b, comment: "Refers to the open matter.")
        case .story: return String(localized: "noun.story.this", defaultValue: "this story", table: "Shell", bundle: b, comment: "Refers to the open story.")
        case .project: return String(localized: "noun.project.this", defaultValue: "this project", table: "Shell", bundle: b, comment: "Refers to the open project.")
        case .claim: return String(localized: "noun.claim.this", defaultValue: "this claim", table: "Shell", bundle: b, comment: "Refers to the open claim.")
        case .engagement: return String(localized: "noun.engagement.this", defaultValue: "this engagement", table: "Shell", bundle: b, comment: "Refers to the open engagement.")
        case .researchCase: return String(localized: "noun.researchCase.this", defaultValue: "this research case", table: "Shell", bundle: b, comment: "Refers to the open research case.")
        case .ownFile: return String(localized: "noun.ownFile.this", defaultValue: "my file", table: "Shell", bundle: b, comment: "Refers to the person's own open file.")
        }
    }

    /// The case's search button.
    public func searchButton(_ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.searchButton", defaultValue: "Search case evidence", table: "Shell", bundle: b, comment: "Case header button: search the evidence of this case.")
        case .matter: return String(localized: "noun.matter.searchButton", defaultValue: "Search matter evidence", table: "Shell", bundle: b, comment: "Matter header button: search this matter's evidence.")
        case .story: return String(localized: "noun.story.searchButton", defaultValue: "Search the story's sources", table: "Shell", bundle: b, comment: "Story header button: search this story's sources.")
        case .project: return String(localized: "noun.project.searchButton", defaultValue: "Search the project's sources", table: "Shell", bundle: b, comment: "Project header button: search this project's sources.")
        case .claim: return String(localized: "noun.claim.searchButton", defaultValue: "Search claim evidence", table: "Shell", bundle: b, comment: "Claim header button: search this claim's evidence.")
        case .engagement: return String(localized: "noun.engagement.searchButton", defaultValue: "Search engagement evidence", table: "Shell", bundle: b, comment: "Engagement header button: search this engagement's evidence.")
        case .researchCase: return String(localized: "noun.researchCase.searchButton", defaultValue: "Search the research case's records", table: "Shell", bundle: b, comment: "Research case header button: search its records.")
        case .ownFile: return String(localized: "noun.ownFile.searchButton", defaultValue: "Search my file's papers", table: "Shell", bundle: b, comment: "Header button: search the papers in my own file.")
        }
    }

    /// The case's Ask button.
    public func askButton(_ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.askButton", defaultValue: "Ask about this case", table: "Shell", bundle: b, comment: "Case header button: ask a question about this case.")
        case .matter: return String(localized: "noun.matter.askButton", defaultValue: "Ask about this matter", table: "Shell", bundle: b, comment: "Header button: ask a question about this matter.")
        case .story: return String(localized: "noun.story.askButton", defaultValue: "Ask about this story", table: "Shell", bundle: b, comment: "Header button: ask a question about this story.")
        case .project: return String(localized: "noun.project.askButton", defaultValue: "Ask about this project", table: "Shell", bundle: b, comment: "Header button: ask a question about this project.")
        case .claim: return String(localized: "noun.claim.askButton", defaultValue: "Ask about this claim", table: "Shell", bundle: b, comment: "Header button: ask a question about this claim.")
        case .engagement: return String(localized: "noun.engagement.askButton", defaultValue: "Ask about this engagement", table: "Shell", bundle: b, comment: "Header button: ask a question about this engagement.")
        case .researchCase: return String(localized: "noun.researchCase.askButton", defaultValue: "Ask about this research case", table: "Shell", bundle: b, comment: "Header button: ask a question about this research case.")
        case .ownFile: return String(localized: "noun.ownFile.askButton", defaultValue: "Ask about my file", table: "Shell", bundle: b, comment: "Header button: ask a question about my own file.")
        }
    }

    /// The case's Auto-fill button.
    public func autoFillButton(_ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.autoFill", defaultValue: "Auto-fill this case", table: "Shell", bundle: b, comment: "Header button: fill in this case automatically from its documents.")
        case .matter: return String(localized: "noun.matter.autoFill", defaultValue: "Auto-fill this matter", table: "Shell", bundle: b, comment: "Header button: auto-fill this matter.")
        case .story: return String(localized: "noun.story.autoFill", defaultValue: "Auto-fill this story", table: "Shell", bundle: b, comment: "Header button: auto-fill this story.")
        case .project: return String(localized: "noun.project.autoFill", defaultValue: "Auto-fill this project", table: "Shell", bundle: b, comment: "Header button: auto-fill this project.")
        case .claim: return String(localized: "noun.claim.autoFill", defaultValue: "Auto-fill this claim", table: "Shell", bundle: b, comment: "Header button: auto-fill this claim.")
        case .engagement: return String(localized: "noun.engagement.autoFill", defaultValue: "Auto-fill this engagement", table: "Shell", bundle: b, comment: "Header button: auto-fill this engagement.")
        case .researchCase: return String(localized: "noun.researchCase.autoFill", defaultValue: "Auto-fill this research case", table: "Shell", bundle: b, comment: "Header button: auto-fill this research case.")
        case .ownFile: return String(localized: "noun.ownFile.autoFill", defaultValue: "Auto-fill my file", table: "Shell", bundle: b, comment: "Header button: auto-fill my own file.")
        }
    }

    /// The case map's search menu.
    public func searchMenu(_ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.searchMenu", defaultValue: "Search this case", table: "Shell", bundle: b, comment: "Map toolbar menu: search the records of this case (not the map).")
        case .matter: return String(localized: "noun.matter.searchMenu", defaultValue: "Search this matter", table: "Shell", bundle: b, comment: "Map toolbar menu: search this matter's records.")
        case .story: return String(localized: "noun.story.searchMenu", defaultValue: "Search this story", table: "Shell", bundle: b, comment: "Map toolbar menu: search this story's records.")
        case .project: return String(localized: "noun.project.searchMenu", defaultValue: "Search this project", table: "Shell", bundle: b, comment: "Map toolbar menu: search this project's records.")
        case .claim: return String(localized: "noun.claim.searchMenu", defaultValue: "Search this claim", table: "Shell", bundle: b, comment: "Map toolbar menu: search this claim's records.")
        case .engagement: return String(localized: "noun.engagement.searchMenu", defaultValue: "Search this engagement", table: "Shell", bundle: b, comment: "Map toolbar menu: search this engagement's records.")
        case .researchCase: return String(localized: "noun.researchCase.searchMenu", defaultValue: "Search this research case", table: "Shell", bundle: b, comment: "Map toolbar menu: search this research case's records.")
        case .ownFile: return String(localized: "noun.ownFile.searchMenu", defaultValue: "Search my file", table: "Shell", bundle: b, comment: "Map toolbar menu: search my own file.")
        }
    }

    /// The case map's tools menu.
    public func toolsMenu(_ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.toolsMenu", defaultValue: "Case tools", table: "Shell", bundle: b, comment: "Map toolbar menu holding the case's tools.")
        case .matter: return String(localized: "noun.matter.toolsMenu", defaultValue: "Matter tools", table: "Shell", bundle: b, comment: "Map toolbar menu holding the matter's tools.")
        case .story: return String(localized: "noun.story.toolsMenu", defaultValue: "Story tools", table: "Shell", bundle: b, comment: "Map toolbar menu holding the story's tools.")
        case .project: return String(localized: "noun.project.toolsMenu", defaultValue: "Project tools", table: "Shell", bundle: b, comment: "Map toolbar menu holding the project's tools.")
        case .claim: return String(localized: "noun.claim.toolsMenu", defaultValue: "Claim tools", table: "Shell", bundle: b, comment: "Map toolbar menu holding the claim's tools.")
        case .engagement: return String(localized: "noun.engagement.toolsMenu", defaultValue: "Engagement tools", table: "Shell", bundle: b, comment: "Map toolbar menu holding the engagement's tools.")
        case .researchCase: return String(localized: "noun.researchCase.toolsMenu", defaultValue: "Research case tools", table: "Shell", bundle: b, comment: "Map toolbar menu holding the research case's tools.")
        case .ownFile: return String(localized: "noun.ownFile.toolsMenu", defaultValue: "My file's tools", table: "Shell", bundle: b, comment: "Map toolbar menu holding the tools for my own file.")
        }
    }

    /// The case map's "Draw the story".
    public func drawStory(_ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.drawStory", defaultValue: "Draw the story", table: "Shell", bundle: b, comment: "Map button: draw the story of the case on the map.")
        case .matter: return String(localized: "noun.matter.drawStory", defaultValue: "Draw the matter's story", table: "Shell", bundle: b, comment: "Map button: draw the matter's story.")
        case .story: return String(localized: "noun.story.drawStory", defaultValue: "Draw the story's trail", table: "Shell", bundle: b, comment: "Map button: draw the trail of the news story.")
        case .project: return String(localized: "noun.project.drawStory", defaultValue: "Draw the project's story", table: "Shell", bundle: b, comment: "Map button: draw the project's story.")
        case .claim: return String(localized: "noun.claim.drawStory", defaultValue: "Draw the claim's story", table: "Shell", bundle: b, comment: "Map button: draw the claim's story.")
        case .engagement: return String(localized: "noun.engagement.drawStory", defaultValue: "Draw the engagement's story", table: "Shell", bundle: b, comment: "Map button: draw the engagement's story.")
        case .researchCase: return String(localized: "noun.researchCase.drawStory", defaultValue: "Draw the research case's story", table: "Shell", bundle: b, comment: "Map button: draw the research case's story.")
        case .ownFile: return String(localized: "noun.ownFile.drawStory", defaultValue: "Draw my file", table: "Shell", bundle: b, comment: "Map button: draw the story of my own file.")
        }
    }

    /// Search aliases the ⌘K palette also matches (comma-separated, in the interface language; the English ones always
    /// match too).
    public func commandAliases(_ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.aliases", defaultValue: "case, cases, investigation, investigations", table: "Shell", bundle: b, comment: "Comma-separated words the command palette (⌘K) also matches for the Cases list. Add the usual synonyms of your language.")
        case .matter: return String(localized: "noun.matter.aliases", defaultValue: "matter, matters, file, files", table: "Shell", bundle: b, comment: "Comma-separated palette search words for a lawyer's Matters list.")
        case .story: return String(localized: "noun.story.aliases", defaultValue: "story, stories, investigation, piece", table: "Shell", bundle: b, comment: "Comma-separated palette search words for a journalist's Stories list.")
        case .project: return String(localized: "noun.project.aliases", defaultValue: "project, projects, study, studies", table: "Shell", bundle: b, comment: "Comma-separated palette search words for a researcher's Projects list.")
        case .claim: return String(localized: "noun.claim.aliases", defaultValue: "claim, claims, referral, referrals, SIU", table: "Shell", bundle: b, comment: "Comma-separated palette search words for an insurance investigator's Claims list. Keep the acronym SIU.")
        case .engagement: return String(localized: "noun.engagement.aliases", defaultValue: "engagement, engagements, assignment, mandate", table: "Shell", bundle: b, comment: "Comma-separated palette search words for a forensic accountant's Engagements list.")
        case .researchCase: return String(localized: "noun.researchCase.aliases", defaultValue: "research case, research cases, family question, lineage", table: "Shell", bundle: b, comment: "Comma-separated palette search words for a genealogist's Research cases list.")
        case .ownFile: return String(localized: "noun.ownFile.aliases", defaultValue: "my files, file, dispute, refund", table: "Shell", bundle: b, comment: "Comma-separated palette search words for a private person's My files list.")
        }
    }

    /// What VoiceOver says for one row of the list ("Matter: Supplier payments").
    public func spoken(_ title: String, _ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.spoken", defaultValue: "Case: \(title)", table: "Shell", bundle: b, comment: "VoiceOver label of one case in a list. The argument is the case's own title (never translated).")
        case .matter: return String(localized: "noun.matter.spoken", defaultValue: "Matter: \(title)", table: "Shell", bundle: b, comment: "VoiceOver label of one matter. The argument is its title.")
        case .story: return String(localized: "noun.story.spoken", defaultValue: "Story: \(title)", table: "Shell", bundle: b, comment: "VoiceOver label of one story. The argument is its title.")
        case .project: return String(localized: "noun.project.spoken", defaultValue: "Project: \(title)", table: "Shell", bundle: b, comment: "VoiceOver label of one project. The argument is its title.")
        case .claim: return String(localized: "noun.claim.spoken", defaultValue: "Claim: \(title)", table: "Shell", bundle: b, comment: "VoiceOver label of one claim. The argument is its title.")
        case .engagement: return String(localized: "noun.engagement.spoken", defaultValue: "Engagement: \(title)", table: "Shell", bundle: b, comment: "VoiceOver label of one engagement. The argument is its title.")
        case .researchCase: return String(localized: "noun.researchCase.spoken", defaultValue: "Research case: \(title)", table: "Shell", bundle: b, comment: "VoiceOver label of one research case. The argument is its title.")
        case .ownFile: return String(localized: "noun.ownFile.spoken", defaultValue: "My file: \(title)", table: "Shell", bundle: b, comment: "VoiceOver label of one of my own files. The argument is its title.")
        }
    }

    /// "1 matter", "3 matters" — with the language's plural forms.
    public func count(_ n: Int, _ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.count", defaultValue: "\(n) cases", table: "Shell", bundle: b, locale: L10n.locale, comment: "A number of cases (plural forms in the catalogue).")
        case .matter: return String(localized: "noun.matter.count", defaultValue: "\(n) matters", table: "Shell", bundle: b, locale: L10n.locale, comment: "A number of matters (plural forms).")
        case .story: return String(localized: "noun.story.count", defaultValue: "\(n) stories", table: "Shell", bundle: b, locale: L10n.locale, comment: "A number of stories (plural forms).")
        case .project: return String(localized: "noun.project.count", defaultValue: "\(n) projects", table: "Shell", bundle: b, locale: L10n.locale, comment: "A number of projects (plural forms).")
        case .claim: return String(localized: "noun.claim.count", defaultValue: "\(n) claims", table: "Shell", bundle: b, locale: L10n.locale, comment: "A number of claims (plural forms).")
        case .engagement: return String(localized: "noun.engagement.count", defaultValue: "\(n) engagements", table: "Shell", bundle: b, locale: L10n.locale, comment: "A number of engagements (plural forms).")
        case .researchCase: return String(localized: "noun.researchCase.count", defaultValue: "\(n) research cases", table: "Shell", bundle: b, locale: L10n.locale, comment: "A number of research cases (plural forms).")
        case .ownFile: return String(localized: "noun.ownFile.count", defaultValue: "\(n) files", table: "Shell", bundle: b, locale: L10n.locale, comment: "A number of the person's own files (plural forms).")
        }
    }

    /// Professional Jobs before any case is open ("Start here — open a matter").
    public func startHere(_ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.startHere", defaultValue: "Start here — open a case", table: "Shell", bundle: b, comment: "Heading on Professional Jobs when no case is open.")
        case .matter: return String(localized: "noun.matter.startHere", defaultValue: "Start here — open a matter", table: "Shell", bundle: b, comment: "Heading on Professional Jobs when no matter is open.")
        case .story: return String(localized: "noun.story.startHere", defaultValue: "Start here — open a story", table: "Shell", bundle: b, comment: "Heading on Professional Jobs when no story is open.")
        case .project: return String(localized: "noun.project.startHere", defaultValue: "Start here — open a project", table: "Shell", bundle: b, comment: "Heading on Professional Jobs when no project is open.")
        case .claim: return String(localized: "noun.claim.startHere", defaultValue: "Start here — open a claim", table: "Shell", bundle: b, comment: "Heading on Professional Jobs when no claim is open.")
        case .engagement: return String(localized: "noun.engagement.startHere", defaultValue: "Start here — open an engagement", table: "Shell", bundle: b, comment: "Heading on Professional Jobs when no engagement is open.")
        case .researchCase: return String(localized: "noun.researchCase.startHere", defaultValue: "Start here — open a research case", table: "Shell", bundle: b, comment: "Heading on Professional Jobs when no research case is open.")
        case .ownFile: return String(localized: "noun.ownFile.startHere", defaultValue: "Start here — open a file", table: "Shell", bundle: b, comment: "Heading on Guided steps when none of the person's files is open.")
        }
    }

    /// The case overview's heading ("This matter at a glance").
    public func atAGlance(_ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.glance", defaultValue: "This case at a glance", table: "Shell", bundle: b, comment: "Heading of the case overview section.")
        case .matter: return String(localized: "noun.matter.glance", defaultValue: "This matter at a glance", table: "Shell", bundle: b, comment: "Heading of the matter overview section.")
        case .story: return String(localized: "noun.story.glance", defaultValue: "This story at a glance", table: "Shell", bundle: b, comment: "Heading of the story overview section.")
        case .project: return String(localized: "noun.project.glance", defaultValue: "This project at a glance", table: "Shell", bundle: b, comment: "Heading of the project overview section.")
        case .claim: return String(localized: "noun.claim.glance", defaultValue: "This claim at a glance", table: "Shell", bundle: b, comment: "Heading of the claim overview section.")
        case .engagement: return String(localized: "noun.engagement.glance", defaultValue: "This engagement at a glance", table: "Shell", bundle: b, comment: "Heading of the engagement overview section.")
        case .researchCase: return String(localized: "noun.researchCase.glance", defaultValue: "This research case at a glance", table: "Shell", bundle: b, comment: "Heading of the research case overview section.")
        case .ownFile: return String(localized: "noun.ownFile.glance", defaultValue: "This file at a glance", table: "Shell", bundle: b, comment: "Heading of the overview of one of the person's own files.")
        }
    }

    /// The Stage section's subtitle ("Move the matter along. Closing is a recorded decision below.").
    public func moveAlong(_ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.moveAlong", defaultValue: "Move the case along. Closing is a recorded decision below.", table: "Shell", bundle: b, comment: "Subtitle of the Stage section of a case.")
        case .matter: return String(localized: "noun.matter.moveAlong", defaultValue: "Move the matter along. Closing is a recorded decision below.", table: "Shell", bundle: b, comment: "Subtitle of the Stage section of a matter.")
        case .story: return String(localized: "noun.story.moveAlong", defaultValue: "Move the story along. Closing is a recorded decision below.", table: "Shell", bundle: b, comment: "Subtitle of the Stage section of a story.")
        case .project: return String(localized: "noun.project.moveAlong", defaultValue: "Move the project along. Closing is a recorded decision below.", table: "Shell", bundle: b, comment: "Subtitle of the Stage section of a project.")
        case .claim: return String(localized: "noun.claim.moveAlong", defaultValue: "Move the claim along. Closing is a recorded decision below.", table: "Shell", bundle: b, comment: "Subtitle of the Stage section of a claim.")
        case .engagement: return String(localized: "noun.engagement.moveAlong", defaultValue: "Move the engagement along. Closing is a recorded decision below.", table: "Shell", bundle: b, comment: "Subtitle of the Stage section of an engagement.")
        case .researchCase: return String(localized: "noun.researchCase.moveAlong", defaultValue: "Move the research case along. Closing is a recorded decision below.", table: "Shell", bundle: b, comment: "Subtitle of the Stage section of a research case.")
        case .ownFile: return String(localized: "noun.ownFile.moveAlong", defaultValue: "Move the file along. Closing is a recorded decision below.", table: "Shell", bundle: b, comment: "Subtitle of the Stage section of the person's own file.")
        }
    }

    /// The composer's hint inside a case ("Ask about this matter — for example: <question>").
    public func askPrompt(example: String, _ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.askPrompt", defaultValue: "Ask about this case — for example: \(example)", table: "Shell", bundle: b, comment: "Placeholder of the question box inside a case. The argument is an example question.")
        case .matter: return String(localized: "noun.matter.askPrompt", defaultValue: "Ask about this matter — for example: \(example)", table: "Shell", bundle: b, comment: "Placeholder of the question box inside a matter. The argument is an example question.")
        case .story: return String(localized: "noun.story.askPrompt", defaultValue: "Ask about this story — for example: \(example)", table: "Shell", bundle: b, comment: "Placeholder of the question box inside a story. The argument is an example question.")
        case .project: return String(localized: "noun.project.askPrompt", defaultValue: "Ask about this project — for example: \(example)", table: "Shell", bundle: b, comment: "Placeholder of the question box inside a project. The argument is an example question.")
        case .claim: return String(localized: "noun.claim.askPrompt", defaultValue: "Ask about this claim — for example: \(example)", table: "Shell", bundle: b, comment: "Placeholder of the question box inside a claim. The argument is an example question.")
        case .engagement: return String(localized: "noun.engagement.askPrompt", defaultValue: "Ask about this engagement — for example: \(example)", table: "Shell", bundle: b, comment: "Placeholder of the question box inside an engagement. The argument is an example question.")
        case .researchCase: return String(localized: "noun.researchCase.askPrompt", defaultValue: "Ask about this research case — for example: \(example)", table: "Shell", bundle: b, comment: "Placeholder of the question box inside a research case. The argument is an example question.")
        case .ownFile: return String(localized: "noun.ownFile.askPrompt", defaultValue: "Ask about this file — for example: \(example)", table: "Shell", bundle: b, comment: "Placeholder of the question box inside the person's own file. The argument is an example question.")
        }
    }

    /// Your work's summary line ("Your matters start with <subject>'s plan and tasks. Your outputs, one click in each matter: <list>.").
    public func profileSummary(subject: String, outputs: String, _ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.profileSummary", defaultValue: "Your cases start with \(subject)'s plan and tasks. Your outputs, one click in each case: \(outputs).", table: "Shell", bundle: b, comment: "Line under Your work. First argument: the subject's name; second: the list of outputs.")
        case .matter: return String(localized: "noun.matter.profileSummary", defaultValue: "Your matters start with \(subject)'s plan and tasks. Your outputs, one click in each matter: \(outputs).", table: "Shell", bundle: b, comment: "Line under Your work (lawyer). First argument: the subject's name; second: the outputs.")
        case .story: return String(localized: "noun.story.profileSummary", defaultValue: "Your stories start with \(subject)'s plan and tasks. Your outputs, one click in each story: \(outputs).", table: "Shell", bundle: b, comment: "Line under Your work (journalist). First argument: the subject's name; second: the outputs.")
        case .project: return String(localized: "noun.project.profileSummary", defaultValue: "Your projects start with \(subject)'s plan and tasks. Your outputs, one click in each project: \(outputs).", table: "Shell", bundle: b, comment: "Line under Your work (researcher). First argument: the subject's name; second: the outputs.")
        case .claim: return String(localized: "noun.claim.profileSummary", defaultValue: "Your claims start with \(subject)'s plan and tasks. Your outputs, one click in each claim: \(outputs).", table: "Shell", bundle: b, comment: "Line under Your work (insurance SIU). First argument: the subject's name; second: the outputs.")
        case .engagement: return String(localized: "noun.engagement.profileSummary", defaultValue: "Your engagements start with \(subject)'s plan and tasks. Your outputs, one click in each engagement: \(outputs).", table: "Shell", bundle: b, comment: "Line under Your work (forensic accountant). First argument: the subject's name; second: the outputs.")
        case .researchCase: return String(localized: "noun.researchCase.profileSummary", defaultValue: "Your research cases start with \(subject)'s plan and tasks. Your outputs, one click in each research case: \(outputs).", table: "Shell", bundle: b, comment: "Line under Your work (genealogist). First argument: the subject's name; second: the outputs.")
        case .ownFile: return String(localized: "noun.ownFile.profileSummary", defaultValue: "Your files start with \(subject)'s plan and tasks. Your outputs, one click in each file: \(outputs).", table: "Shell", bundle: b, comment: "Line under Your work (a private person). First argument: the subject's name; second: the outputs.")
        }
    }

    // MARK: Shell sentences (one complete sentence per concept)

    /// The map button that makes a found name a person of the case (“Add “Asha Rao” to this matter”).
    public func addFoundName(name: String, _ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.addFoundName", defaultValue: "Add “\(name)” to this case", table: "Shell", bundle: b, comment: "Map button. The argument is a name as found in the documents (never translated) (case)")
        case .matter: return String(localized: "noun.matter.addFoundName", defaultValue: "Add “\(name)” to this matter", table: "Shell", bundle: b, comment: "Map button. The argument is a name as found in the documents (never translated) (matter)")
        case .story: return String(localized: "noun.story.addFoundName", defaultValue: "Add “\(name)” to this story", table: "Shell", bundle: b, comment: "Map button. The argument is a name as found in the documents (never translated) (story)")
        case .project: return String(localized: "noun.project.addFoundName", defaultValue: "Add “\(name)” to this project", table: "Shell", bundle: b, comment: "Map button. The argument is a name as found in the documents (never translated) (project)")
        case .claim: return String(localized: "noun.claim.addFoundName", defaultValue: "Add “\(name)” to this claim", table: "Shell", bundle: b, comment: "Map button. The argument is a name as found in the documents (never translated) (claim)")
        case .engagement: return String(localized: "noun.engagement.addFoundName", defaultValue: "Add “\(name)” to this engagement", table: "Shell", bundle: b, comment: "Map button. The argument is a name as found in the documents (never translated) (engagement)")
        case .researchCase: return String(localized: "noun.researchCase.addFoundName", defaultValue: "Add “\(name)” to this research case", table: "Shell", bundle: b, comment: "Map button. The argument is a name as found in the documents (never translated) (researchCase)")
        case .ownFile: return String(localized: "noun.ownFile.addFoundName", defaultValue: "Add “\(name)” to my file", table: "Shell", bundle: b, comment: "Map button. The argument is a name as found in the documents (never translated) (ownFile)")
        }
    }

    /// The map's note on the names found in the documents that are not people of the case (all of them drawn faded). One
    /// whole sentence per concept (GUI walk 2026-12-12: “this case” pasted into one sentence read “von dieser Fall” in German).
    public func foundNames(total: Int, _ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .`case`: return String(localized: "noun.case.foundNames", defaultValue: "\(total) names in the documents are not people of this case — drawn faded; select one to add it.", table: "Shell", bundle: b, locale: L10n.locale, comment: "Case map note: names found in the documents that are not people of the case (plural forms).")
        case .matter: return String(localized: "noun.matter.foundNames", defaultValue: "\(total) names in the documents are not people of this matter — drawn faded; select one to add it.", table: "Shell", bundle: b, locale: L10n.locale, comment: "Case map note: names found in the documents that are not people of the matter (plural forms).")
        case .story: return String(localized: "noun.story.foundNames", defaultValue: "\(total) names in the documents are not people of this story — drawn faded; select one to add it.", table: "Shell", bundle: b, locale: L10n.locale, comment: "Case map note: names found in the documents that are not people of the story (plural forms).")
        case .project: return String(localized: "noun.project.foundNames", defaultValue: "\(total) names in the documents are not people of this project — drawn faded; select one to add it.", table: "Shell", bundle: b, locale: L10n.locale, comment: "Case map note: names found in the documents that are not people of the project (plural forms).")
        case .claim: return String(localized: "noun.claim.foundNames", defaultValue: "\(total) names in the documents are not people of this claim — drawn faded; select one to add it.", table: "Shell", bundle: b, locale: L10n.locale, comment: "Case map note: names found in the documents that are not people of the claim (plural forms).")
        case .engagement: return String(localized: "noun.engagement.foundNames", defaultValue: "\(total) names in the documents are not people of this engagement — drawn faded; select one to add it.", table: "Shell", bundle: b, locale: L10n.locale, comment: "Case map note: names found in the documents that are not people of the engagement (plural forms).")
        case .researchCase: return String(localized: "noun.researchCase.foundNames", defaultValue: "\(total) names in the documents are not people of this research case — drawn faded; select one to add it.", table: "Shell", bundle: b, locale: L10n.locale, comment: "Case map note: names found in the documents that are not people of the researchCase (plural forms).")
        case .ownFile: return String(localized: "noun.ownFile.foundNames", defaultValue: "\(total) names in the documents are not people of my file — drawn faded; select one to add it.", table: "Shell", bundle: b, locale: L10n.locale, comment: "Case map note: names found in the documents that are not people of the ownFile (plural forms).")
        }
    }

    /// The same when only the names found most often are drawn and the rest are counted.
    public func foundNamesCapped(total: Int, drawn: Int, counted: Int, _ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .`case`: return String(localized: "noun.case.foundNamesCapped", defaultValue: "\(total) names in the documents are not people of this case — the \(drawn) named most often are drawn faded (select one to add it); the other \(counted) are counted, not drawn.", table: "Shell", bundle: b, locale: L10n.locale, comment: "Case map note: names found in the documents that are not people of the case; the first number is the total, then how many are drawn, then how many are only counted.")
        case .matter: return String(localized: "noun.matter.foundNamesCapped", defaultValue: "\(total) names in the documents are not people of this matter — the \(drawn) named most often are drawn faded (select one to add it); the other \(counted) are counted, not drawn.", table: "Shell", bundle: b, locale: L10n.locale, comment: "Case map note: names found in the documents that are not people of the matter; the first number is the total, then how many are drawn, then how many are only counted.")
        case .story: return String(localized: "noun.story.foundNamesCapped", defaultValue: "\(total) names in the documents are not people of this story — the \(drawn) named most often are drawn faded (select one to add it); the other \(counted) are counted, not drawn.", table: "Shell", bundle: b, locale: L10n.locale, comment: "Case map note: names found in the documents that are not people of the story; the first number is the total, then how many are drawn, then how many are only counted.")
        case .project: return String(localized: "noun.project.foundNamesCapped", defaultValue: "\(total) names in the documents are not people of this project — the \(drawn) named most often are drawn faded (select one to add it); the other \(counted) are counted, not drawn.", table: "Shell", bundle: b, locale: L10n.locale, comment: "Case map note: names found in the documents that are not people of the project; the first number is the total, then how many are drawn, then how many are only counted.")
        case .claim: return String(localized: "noun.claim.foundNamesCapped", defaultValue: "\(total) names in the documents are not people of this claim — the \(drawn) named most often are drawn faded (select one to add it); the other \(counted) are counted, not drawn.", table: "Shell", bundle: b, locale: L10n.locale, comment: "Case map note: names found in the documents that are not people of the claim; the first number is the total, then how many are drawn, then how many are only counted.")
        case .engagement: return String(localized: "noun.engagement.foundNamesCapped", defaultValue: "\(total) names in the documents are not people of this engagement — the \(drawn) named most often are drawn faded (select one to add it); the other \(counted) are counted, not drawn.", table: "Shell", bundle: b, locale: L10n.locale, comment: "Case map note: names found in the documents that are not people of the engagement; the first number is the total, then how many are drawn, then how many are only counted.")
        case .researchCase: return String(localized: "noun.researchCase.foundNamesCapped", defaultValue: "\(total) names in the documents are not people of this research case — the \(drawn) named most often are drawn faded (select one to add it); the other \(counted) are counted, not drawn.", table: "Shell", bundle: b, locale: L10n.locale, comment: "Case map note: names found in the documents that are not people of the researchCase; the first number is the total, then how many are drawn, then how many are only counted.")
        case .ownFile: return String(localized: "noun.ownFile.foundNamesCapped", defaultValue: "\(total) names in the documents are not people of my file — the \(drawn) named most often are drawn faded (select one to add it); the other \(counted) are counted, not drawn.", table: "Shell", bundle: b, locale: L10n.locale, comment: "Case map note: names found in the documents that are not people of the ownFile; the first number is the total, then how many are drawn, then how many are only counted.")
        }
    }

    /// Its tooltip.
    public func addFoundNameHelp(_ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.addFoundNameHelp", defaultValue: "Makes this name a person of this case, linked to the name in the documents. Nothing else changes.", table: "Shell", bundle: b, comment: "Tooltip of the map button that adds a found name as a person (case)")
        case .matter: return String(localized: "noun.matter.addFoundNameHelp", defaultValue: "Makes this name a person of this matter, linked to the name in the documents. Nothing else changes.", table: "Shell", bundle: b, comment: "Tooltip of the map button that adds a found name as a person (matter)")
        case .story: return String(localized: "noun.story.addFoundNameHelp", defaultValue: "Makes this name a person of this story, linked to the name in the documents. Nothing else changes.", table: "Shell", bundle: b, comment: "Tooltip of the map button that adds a found name as a person (story)")
        case .project: return String(localized: "noun.project.addFoundNameHelp", defaultValue: "Makes this name a person of this project, linked to the name in the documents. Nothing else changes.", table: "Shell", bundle: b, comment: "Tooltip of the map button that adds a found name as a person (project)")
        case .claim: return String(localized: "noun.claim.addFoundNameHelp", defaultValue: "Makes this name a person of this claim, linked to the name in the documents. Nothing else changes.", table: "Shell", bundle: b, comment: "Tooltip of the map button that adds a found name as a person (claim)")
        case .engagement: return String(localized: "noun.engagement.addFoundNameHelp", defaultValue: "Makes this name a person of this engagement, linked to the name in the documents. Nothing else changes.", table: "Shell", bundle: b, comment: "Tooltip of the map button that adds a found name as a person (engagement)")
        case .researchCase: return String(localized: "noun.researchCase.addFoundNameHelp", defaultValue: "Makes this name a person of this research case, linked to the name in the documents. Nothing else changes.", table: "Shell", bundle: b, comment: "Tooltip of the map button that adds a found name as a person (researchCase)")
        case .ownFile: return String(localized: "noun.ownFile.addFoundNameHelp", defaultValue: "Makes this name a person of my file, linked to the name in the documents. Nothing else changes.", table: "Shell", bundle: b, comment: "Tooltip of the map button that adds a found name as a person (ownFile)")
        }
    }

    /// The map's status after adding a found name.
    public func personAdded(name: String, _ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.personAdded", defaultValue: "\(name) is now a person of this case; their lines from the documents are drawn.", table: "Shell", bundle: b, comment: "Map status line. The argument is the person's name (never translated) (case)")
        case .matter: return String(localized: "noun.matter.personAdded", defaultValue: "\(name) is now a person of this matter; their lines from the documents are drawn.", table: "Shell", bundle: b, comment: "Map status line. The argument is the person's name (never translated) (matter)")
        case .story: return String(localized: "noun.story.personAdded", defaultValue: "\(name) is now a person of this story; their lines from the documents are drawn.", table: "Shell", bundle: b, comment: "Map status line. The argument is the person's name (never translated) (story)")
        case .project: return String(localized: "noun.project.personAdded", defaultValue: "\(name) is now a person of this project; their lines from the documents are drawn.", table: "Shell", bundle: b, comment: "Map status line. The argument is the person's name (never translated) (project)")
        case .claim: return String(localized: "noun.claim.personAdded", defaultValue: "\(name) is now a person of this claim; their lines from the documents are drawn.", table: "Shell", bundle: b, comment: "Map status line. The argument is the person's name (never translated) (claim)")
        case .engagement: return String(localized: "noun.engagement.personAdded", defaultValue: "\(name) is now a person of this engagement; their lines from the documents are drawn.", table: "Shell", bundle: b, comment: "Map status line. The argument is the person's name (never translated) (engagement)")
        case .researchCase: return String(localized: "noun.researchCase.personAdded", defaultValue: "\(name) is now a person of this research case; their lines from the documents are drawn.", table: "Shell", bundle: b, comment: "Map status line. The argument is the person's name (never translated) (researchCase)")
        case .ownFile: return String(localized: "noun.ownFile.personAdded", defaultValue: "\(name) is now a person of my file; their lines from the documents are drawn.", table: "Shell", bundle: b, comment: "Map status line. The argument is the person's name (never translated) (ownFile)")
        }
    }

    /// Home's Start button tooltip.
    public func homeStartHelp(_ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.homeStartHelp", defaultValue: "Opens “New case…”: type the question the case is to answer (or a title), then add its documents.", table: "Shell", bundle: b, comment: "Tooltip of Home's first button (case)")
        case .matter: return String(localized: "noun.matter.homeStartHelp", defaultValue: "Opens “New matter…”: type the question the matter is to answer (or a title), then add its documents.", table: "Shell", bundle: b, comment: "Tooltip of Home's first button (matter)")
        case .story: return String(localized: "noun.story.homeStartHelp", defaultValue: "Opens “New story…”: type the question the story is to answer (or a title), then add its documents.", table: "Shell", bundle: b, comment: "Tooltip of Home's first button (story)")
        case .project: return String(localized: "noun.project.homeStartHelp", defaultValue: "Opens “New project…”: type the question the project is to answer (or a title), then add its documents.", table: "Shell", bundle: b, comment: "Tooltip of Home's first button (project)")
        case .claim: return String(localized: "noun.claim.homeStartHelp", defaultValue: "Opens “New claim…”: type the question the claim is to answer (or a title), then add its documents.", table: "Shell", bundle: b, comment: "Tooltip of Home's first button (claim)")
        case .engagement: return String(localized: "noun.engagement.homeStartHelp", defaultValue: "Opens “New engagement…”: type the question the engagement is to answer (or a title), then add its documents.", table: "Shell", bundle: b, comment: "Tooltip of Home's first button (engagement)")
        case .researchCase: return String(localized: "noun.researchCase.homeStartHelp", defaultValue: "Opens “New research case…”: type the question the research case is to answer (or a title), then add its documents.", table: "Shell", bundle: b, comment: "Tooltip of Home's first button (researchCase)")
        case .ownFile: return String(localized: "noun.ownFile.homeStartHelp", defaultValue: "Opens “New file…”: type the question the file is to answer (or a title), then add its documents.", table: "Shell", bundle: b, comment: "Tooltip of Home's first button (ownFile)")
        }
    }

    /// Home's Resume button tooltip.
    public func homeResumeHelp(_ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.homeResumeHelp", defaultValue: "Open Cases with the ones you can return to — each opens where you left it.", table: "Shell", bundle: b, comment: "Tooltip of Home's second button (case)")
        case .matter: return String(localized: "noun.matter.homeResumeHelp", defaultValue: "Open Matters with the ones you can return to — each opens where you left it.", table: "Shell", bundle: b, comment: "Tooltip of Home's second button (matter)")
        case .story: return String(localized: "noun.story.homeResumeHelp", defaultValue: "Open Stories with the ones you can return to — each opens where you left it.", table: "Shell", bundle: b, comment: "Tooltip of Home's second button (story)")
        case .project: return String(localized: "noun.project.homeResumeHelp", defaultValue: "Open Projects with the ones you can return to — each opens where you left it.", table: "Shell", bundle: b, comment: "Tooltip of Home's second button (project)")
        case .claim: return String(localized: "noun.claim.homeResumeHelp", defaultValue: "Open Claims with the ones you can return to — each opens where you left it.", table: "Shell", bundle: b, comment: "Tooltip of Home's second button (claim)")
        case .engagement: return String(localized: "noun.engagement.homeResumeHelp", defaultValue: "Open Engagements with the ones you can return to — each opens where you left it.", table: "Shell", bundle: b, comment: "Tooltip of Home's second button (engagement)")
        case .researchCase: return String(localized: "noun.researchCase.homeResumeHelp", defaultValue: "Open Research cases with the ones you can return to — each opens where you left it.", table: "Shell", bundle: b, comment: "Tooltip of Home's second button (researchCase)")
        case .ownFile: return String(localized: "noun.ownFile.homeResumeHelp", defaultValue: "Open My files with the ones you can return to — each opens where you left it.", table: "Shell", bundle: b, comment: "Tooltip of Home's second button (ownFile)")
        }
    }

    /// The line under Everything else's title.
    public func everythingElseLead(_ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.everythingElseLead", defaultValue: "Every specialist screen. None is needed for an ordinary case: start and resume in Cases, add and review documents in Evidence, search or ask in Search, find saved work in Outputs. Each screen here is also in the ⌘K palette.", table: "Shell", bundle: b, comment: "Line under the Everything else title (case)")
        case .matter: return String(localized: "noun.matter.everythingElseLead", defaultValue: "Every specialist screen. None is needed for an ordinary matter: start and resume in Matters, add and review documents in Evidence, search or ask in Search, find saved work in Outputs. Each screen here is also in the ⌘K palette.", table: "Shell", bundle: b, comment: "Line under the Everything else title (matter)")
        case .story: return String(localized: "noun.story.everythingElseLead", defaultValue: "Every specialist screen. None is needed for an ordinary story: start and resume in Stories, add and review documents in Evidence, search or ask in Search, find saved work in Outputs. Each screen here is also in the ⌘K palette.", table: "Shell", bundle: b, comment: "Line under the Everything else title (story)")
        case .project: return String(localized: "noun.project.everythingElseLead", defaultValue: "Every specialist screen. None is needed for an ordinary project: start and resume in Projects, add and review documents in Evidence, search or ask in Search, find saved work in Outputs. Each screen here is also in the ⌘K palette.", table: "Shell", bundle: b, comment: "Line under the Everything else title (project)")
        case .claim: return String(localized: "noun.claim.everythingElseLead", defaultValue: "Every specialist screen. None is needed for an ordinary claim: start and resume in Claims, add and review documents in Evidence, search or ask in Search, find saved work in Outputs. Each screen here is also in the ⌘K palette.", table: "Shell", bundle: b, comment: "Line under the Everything else title (claim)")
        case .engagement: return String(localized: "noun.engagement.everythingElseLead", defaultValue: "Every specialist screen. None is needed for an ordinary engagement: start and resume in Engagements, add and review documents in Evidence, search or ask in Search, find saved work in Outputs. Each screen here is also in the ⌘K palette.", table: "Shell", bundle: b, comment: "Line under the Everything else title (engagement)")
        case .researchCase: return String(localized: "noun.researchCase.everythingElseLead", defaultValue: "Every specialist screen. None is needed for an ordinary research case: start and resume in Research cases, add and review documents in Evidence, search or ask in Search, find saved work in Outputs. Each screen here is also in the ⌘K palette.", table: "Shell", bundle: b, comment: "Line under the Everything else title (researchCase)")
        case .ownFile: return String(localized: "noun.ownFile.everythingElseLead", defaultValue: "Every specialist screen. None is needed for an ordinary file: start and resume in My files, add and review documents in Evidence, search or ask in Search, find saved work in Outputs. Each screen here is also in the ⌘K palette.", table: "Shell", bundle: b, comment: "Line under the Everything else title (ownFile)")
        }
    }

    /// The New case sheet's first line (without a profession line).
    public func newSheetIntro(_ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.newSheetIntro", defaultValue: "Type the question the case is to answer; that is all a case needs to begin. Add documents, people and work when you are ready.", table: "Shell", bundle: b, comment: "First line of the New case sheet (case)")
        case .matter: return String(localized: "noun.matter.newSheetIntro", defaultValue: "Type the question the matter is to answer; that is all a matter needs to begin. Add documents, people and work when you are ready.", table: "Shell", bundle: b, comment: "First line of the New case sheet (matter)")
        case .story: return String(localized: "noun.story.newSheetIntro", defaultValue: "Type the question the story is to answer; that is all a story needs to begin. Add documents, people and work when you are ready.", table: "Shell", bundle: b, comment: "First line of the New case sheet (story)")
        case .project: return String(localized: "noun.project.newSheetIntro", defaultValue: "Type the question the project is to answer; that is all a project needs to begin. Add documents, people and work when you are ready.", table: "Shell", bundle: b, comment: "First line of the New case sheet (project)")
        case .claim: return String(localized: "noun.claim.newSheetIntro", defaultValue: "Type the question the claim is to answer; that is all a claim needs to begin. Add documents, people and work when you are ready.", table: "Shell", bundle: b, comment: "First line of the New case sheet (claim)")
        case .engagement: return String(localized: "noun.engagement.newSheetIntro", defaultValue: "Type the question the engagement is to answer; that is all an engagement needs to begin. Add documents, people and work when you are ready.", table: "Shell", bundle: b, comment: "First line of the New case sheet (engagement)")
        case .researchCase: return String(localized: "noun.researchCase.newSheetIntro", defaultValue: "Type the question the research case is to answer; that is all a research case needs to begin. Add documents, people and work when you are ready.", table: "Shell", bundle: b, comment: "First line of the New case sheet (researchCase)")
        case .ownFile: return String(localized: "noun.ownFile.newSheetIntro", defaultValue: "Type the question the file is to answer; that is all a file needs to begin. Add documents, people and work when you are ready.", table: "Shell", bundle: b, comment: "First line of the New case sheet (ownFile)")
        }
    }

    /// The New case sheet's first section (“The matter”).
    public func newSheetSection(_ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.newSheetSection", defaultValue: "The case", table: "Shell", bundle: b, comment: "Section title of the New case sheet (case)")
        case .matter: return String(localized: "noun.matter.newSheetSection", defaultValue: "The matter", table: "Shell", bundle: b, comment: "Section title of the New case sheet (matter)")
        case .story: return String(localized: "noun.story.newSheetSection", defaultValue: "The story", table: "Shell", bundle: b, comment: "Section title of the New case sheet (story)")
        case .project: return String(localized: "noun.project.newSheetSection", defaultValue: "The project", table: "Shell", bundle: b, comment: "Section title of the New case sheet (project)")
        case .claim: return String(localized: "noun.claim.newSheetSection", defaultValue: "The claim", table: "Shell", bundle: b, comment: "Section title of the New case sheet (claim)")
        case .engagement: return String(localized: "noun.engagement.newSheetSection", defaultValue: "The engagement", table: "Shell", bundle: b, comment: "Section title of the New case sheet (engagement)")
        case .researchCase: return String(localized: "noun.researchCase.newSheetSection", defaultValue: "The research case", table: "Shell", bundle: b, comment: "Section title of the New case sheet (researchCase)")
        case .ownFile: return String(localized: "noun.ownFile.newSheetSection", defaultValue: "The file", table: "Shell", bundle: b, comment: "Section title of the New case sheet (ownFile)")
        }
    }

    /// The New case sheet's workspace choice for a new workspace.
    public func newWorkspace(_ b: Bundle = L10n.bundle) -> String {
        switch self {
        case .case: return String(localized: "noun.case.newWorkspace", defaultValue: "New workspace for this case", table: "Shell", bundle: b, comment: "Picker option in the New case sheet: create a new workspace for this case (case)")
        case .matter: return String(localized: "noun.matter.newWorkspace", defaultValue: "New workspace for this matter", table: "Shell", bundle: b, comment: "Picker option in the New case sheet: create a new workspace for this case (matter)")
        case .story: return String(localized: "noun.story.newWorkspace", defaultValue: "New workspace for this story", table: "Shell", bundle: b, comment: "Picker option in the New case sheet: create a new workspace for this case (story)")
        case .project: return String(localized: "noun.project.newWorkspace", defaultValue: "New workspace for this project", table: "Shell", bundle: b, comment: "Picker option in the New case sheet: create a new workspace for this case (project)")
        case .claim: return String(localized: "noun.claim.newWorkspace", defaultValue: "New workspace for this claim", table: "Shell", bundle: b, comment: "Picker option in the New case sheet: create a new workspace for this case (claim)")
        case .engagement: return String(localized: "noun.engagement.newWorkspace", defaultValue: "New workspace for this engagement", table: "Shell", bundle: b, comment: "Picker option in the New case sheet: create a new workspace for this case (engagement)")
        case .researchCase: return String(localized: "noun.researchCase.newWorkspace", defaultValue: "New workspace for this research case", table: "Shell", bundle: b, comment: "Picker option in the New case sheet: create a new workspace for this case (researchCase)")
        case .ownFile: return String(localized: "noun.ownFile.newWorkspace", defaultValue: "New workspace for my file", table: "Shell", bundle: b, comment: "Picker option in the New case sheet: create a new workspace for this case (ownFile)")
        }
    }
    /// The concept whose stable English word this is ("matter", "research case", "file"); unknown words fall back to `case`.
    public static func from(conceptWord: String) -> CaseNoun { allCases.first { $0.conceptWord == conceptWord } ?? .case }
}
