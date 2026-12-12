//
//  CaseMapStoredNounText.swift
//  Kalsmritikosh
//
//  GUI walk 2026-12-12, remaining 1 (the rest of 3666213e): the map story's recorded sentences that name the case in the
//  profession's word ("Belongs to this case — from the case file", "Found in the documents — not a person of this case",
//  "Named in 2 document(s) of this case, 3 time(s).", the approver-same-name lines, a hypothesis's, a lead's and a task's
//  belongs line, an approval's belongs line, the mention and email lines) and the line that quotes a document's verb.
//  They stay recorded in English with "this case", exactly as CaseMapStoryRules writes them (map versions, the rules'
//  comparisons and old versions unchanged; no schema change). On screen each is one whole sentence per case noun (8 nouns)
//  in the interface language (Shell `map.story.<noun>.*`, `map.story.related.<kind>`), the noun's own form in each
//  language — never "this case" pasted into a translated sentence. Names, quotations and labels inside stay as recorded.
//  The per-noun functions are written from one table (same English per noun as CaseMapHoverCard.worded gives); `line`
//  recognises the recorded English.
//

import Foundation

public nonisolated enum CaseMapStoredNounText {

    static func belongs(_ n: CaseNoun) -> String {
        switch n {
        case .`case`: return String(localized: "map.story.case.belongs", defaultValue: "Belongs to this case — from the case file", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a line joining an item to the case.")
        case .matter: return String(localized: "map.story.matter.belongs", defaultValue: "Belongs to this matter — from the case file", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a line joining an item to the matter.")
        case .story: return String(localized: "map.story.story.belongs", defaultValue: "Belongs to this story — from the case file", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a line joining an item to the story.")
        case .project: return String(localized: "map.story.project.belongs", defaultValue: "Belongs to this project — from the case file", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a line joining an item to the project.")
        case .claim: return String(localized: "map.story.claim.belongs", defaultValue: "Belongs to this claim — from the case file", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a line joining an item to the claim.")
        case .engagement: return String(localized: "map.story.engagement.belongs", defaultValue: "Belongs to this engagement — from the case file", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a line joining an item to the engagement.")
        case .researchCase: return String(localized: "map.story.researchCase.belongs", defaultValue: "Belongs to this research case — from the case file", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a line joining an item to the research case.")
        case .ownFile: return String(localized: "map.story.ownFile.belongs", defaultValue: "Belongs to my file — from the case file", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a line joining an item to the file.")
        }
    }

    static func found(_ n: CaseNoun) -> String {
        switch n {
        case .`case`: return String(localized: "map.story.case.found", defaultValue: "Found in the documents — not a person of this case", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a name found in the documents that is not a person of the case.")
        case .matter: return String(localized: "map.story.matter.found", defaultValue: "Found in the documents — not a person of this matter", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a name found in the documents that is not a person of the matter.")
        case .story: return String(localized: "map.story.story.found", defaultValue: "Found in the documents — not a person of this story", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a name found in the documents that is not a person of the story.")
        case .project: return String(localized: "map.story.project.found", defaultValue: "Found in the documents — not a person of this project", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a name found in the documents that is not a person of the project.")
        case .claim: return String(localized: "map.story.claim.found", defaultValue: "Found in the documents — not a person of this claim", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a name found in the documents that is not a person of the claim.")
        case .engagement: return String(localized: "map.story.engagement.found", defaultValue: "Found in the documents — not a person of this engagement", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a name found in the documents that is not a person of the engagement.")
        case .researchCase: return String(localized: "map.story.researchCase.found", defaultValue: "Found in the documents — not a person of this research case", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a name found in the documents that is not a person of the research case.")
        case .ownFile: return String(localized: "map.story.ownFile.found", defaultValue: "Found in the documents — not a person of my file", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a name found in the documents that is not a person of the file.")
        }
    }

    static func allegation(_ n: CaseNoun, label: String) -> String {
        switch n {
        case .`case`: return String(localized: "map.story.case.allegation", defaultValue: "\(label) is recorded in this case's file. Belonging to the case says nothing about whether it is true.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an allegation's line to the case exists. The argument is the allegation's label as recorded (never translated).")
        case .matter: return String(localized: "map.story.matter.allegation", defaultValue: "\(label) is recorded in this matter's file. Belonging to the matter says nothing about whether it is true.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an allegation's line to the matter exists. The argument is the allegation's label as recorded (never translated).")
        case .story: return String(localized: "map.story.story.allegation", defaultValue: "\(label) is recorded in this story's file. Belonging to the story says nothing about whether it is true.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an allegation's line to the story exists. The argument is the allegation's label as recorded (never translated).")
        case .project: return String(localized: "map.story.project.allegation", defaultValue: "\(label) is recorded in this project's file. Belonging to the project says nothing about whether it is true.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an allegation's line to the project exists. The argument is the allegation's label as recorded (never translated).")
        case .claim: return String(localized: "map.story.claim.allegation", defaultValue: "\(label) is recorded in this claim's file. Belonging to the claim says nothing about whether it is true.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an allegation's line to the claim exists. The argument is the allegation's label as recorded (never translated).")
        case .engagement: return String(localized: "map.story.engagement.allegation", defaultValue: "\(label) is recorded in this engagement's file. Belonging to the engagement says nothing about whether it is true.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an allegation's line to the engagement exists. The argument is the allegation's label as recorded (never translated).")
        case .researchCase: return String(localized: "map.story.researchCase.allegation", defaultValue: "\(label) is recorded in this research case's file. Belonging to the research case says nothing about whether it is true.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an allegation's line to the research case exists. The argument is the allegation's label as recorded (never translated).")
        case .ownFile: return String(localized: "map.story.ownFile.allegation", defaultValue: "\(label) is recorded in my file. Belonging to my file says nothing about whether it is true.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an allegation's line to the file exists. The argument is the allegation's label as recorded (never translated).")
        }
    }

    static func hypothesis(_ n: CaseNoun) -> String {
        switch n {
        case .`case`: return String(localized: "map.story.case.hypothesis", defaultValue: "Recorded in this case's file as a hypothesis. A working idea, not a finding.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why a hypothesis's line to the case exists.")
        case .matter: return String(localized: "map.story.matter.hypothesis", defaultValue: "Recorded in this matter's file as a hypothesis. A working idea, not a finding.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why a hypothesis's line to the matter exists.")
        case .story: return String(localized: "map.story.story.hypothesis", defaultValue: "Recorded in this story's file as a hypothesis. A working idea, not a finding.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why a hypothesis's line to the story exists.")
        case .project: return String(localized: "map.story.project.hypothesis", defaultValue: "Recorded in this project's file as a hypothesis. A working idea, not a finding.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why a hypothesis's line to the project exists.")
        case .claim: return String(localized: "map.story.claim.hypothesis", defaultValue: "Recorded in this claim's file as a hypothesis. A working idea, not a finding.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why a hypothesis's line to the claim exists.")
        case .engagement: return String(localized: "map.story.engagement.hypothesis", defaultValue: "Recorded in this engagement's file as a hypothesis. A working idea, not a finding.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why a hypothesis's line to the engagement exists.")
        case .researchCase: return String(localized: "map.story.researchCase.hypothesis", defaultValue: "Recorded in this research case's file as a hypothesis. A working idea, not a finding.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why a hypothesis's line to the research case exists.")
        case .ownFile: return String(localized: "map.story.ownFile.hypothesis", defaultValue: "Recorded in my file as a hypothesis. A working idea, not a finding.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why a hypothesis's line to the file exists.")
        }
    }

    static func lead(_ n: CaseNoun) -> String {
        switch n {
        case .`case`: return String(localized: "map.story.case.lead", defaultValue: "Recorded in this case's file as a lead. A working idea, not a finding.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why a lead's line to the case exists.")
        case .matter: return String(localized: "map.story.matter.lead", defaultValue: "Recorded in this matter's file as a lead. A working idea, not a finding.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why a lead's line to the matter exists.")
        case .story: return String(localized: "map.story.story.lead", defaultValue: "Recorded in this story's file as a lead. A working idea, not a finding.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why a lead's line to the story exists.")
        case .project: return String(localized: "map.story.project.lead", defaultValue: "Recorded in this project's file as a lead. A working idea, not a finding.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why a lead's line to the project exists.")
        case .claim: return String(localized: "map.story.claim.lead", defaultValue: "Recorded in this claim's file as a lead. A working idea, not a finding.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why a lead's line to the claim exists.")
        case .engagement: return String(localized: "map.story.engagement.lead", defaultValue: "Recorded in this engagement's file as a lead. A working idea, not a finding.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why a lead's line to the engagement exists.")
        case .researchCase: return String(localized: "map.story.researchCase.lead", defaultValue: "Recorded in this research case's file as a lead. A working idea, not a finding.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why a lead's line to the research case exists.")
        case .ownFile: return String(localized: "map.story.ownFile.lead", defaultValue: "Recorded in my file as a lead. A working idea, not a finding.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why a lead's line to the file exists.")
        }
    }

    static func task(_ n: CaseNoun) -> String {
        switch n {
        case .`case`: return String(localized: "map.story.case.task", defaultValue: "Work of this case; no question is named for it yet.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why a task's line to the case exists.")
        case .matter: return String(localized: "map.story.matter.task", defaultValue: "Work of this matter; no question is named for it yet.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why a task's line to the matter exists.")
        case .story: return String(localized: "map.story.story.task", defaultValue: "Work of this story; no question is named for it yet.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why a task's line to the story exists.")
        case .project: return String(localized: "map.story.project.task", defaultValue: "Work of this project; no question is named for it yet.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why a task's line to the project exists.")
        case .claim: return String(localized: "map.story.claim.task", defaultValue: "Work of this claim; no question is named for it yet.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why a task's line to the claim exists.")
        case .engagement: return String(localized: "map.story.engagement.task", defaultValue: "Work of this engagement; no question is named for it yet.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why a task's line to the engagement exists.")
        case .researchCase: return String(localized: "map.story.researchCase.task", defaultValue: "Work of this research case; no question is named for it yet.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why a task's line to the research case exists.")
        case .ownFile: return String(localized: "map.story.ownFile.task", defaultValue: "Work of my file; no question is named for it yet.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why a task's line to the file exists.")
        }
    }

    static func approvalPayment(_ n: CaseNoun, subject: String) -> String {
        switch n {
        case .`case`: return String(localized: "map.story.case.approvalPayment", defaultValue: "An approval recorded in this case (payment: \(subject)).", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an approval of a payment belongs to the case. The argument is the payment as recorded (never translated).")
        case .matter: return String(localized: "map.story.matter.approvalPayment", defaultValue: "An approval recorded in this matter (payment: \(subject)).", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an approval of a payment belongs to the matter. The argument is the payment as recorded (never translated).")
        case .story: return String(localized: "map.story.story.approvalPayment", defaultValue: "An approval recorded in this story (payment: \(subject)).", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an approval of a payment belongs to the story. The argument is the payment as recorded (never translated).")
        case .project: return String(localized: "map.story.project.approvalPayment", defaultValue: "An approval recorded in this project (payment: \(subject)).", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an approval of a payment belongs to the project. The argument is the payment as recorded (never translated).")
        case .claim: return String(localized: "map.story.claim.approvalPayment", defaultValue: "An approval recorded in this claim (payment: \(subject)).", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an approval of a payment belongs to the claim. The argument is the payment as recorded (never translated).")
        case .engagement: return String(localized: "map.story.engagement.approvalPayment", defaultValue: "An approval recorded in this engagement (payment: \(subject)).", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an approval of a payment belongs to the engagement. The argument is the payment as recorded (never translated).")
        case .researchCase: return String(localized: "map.story.researchCase.approvalPayment", defaultValue: "An approval recorded in this research case (payment: \(subject)).", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an approval of a payment belongs to the research case. The argument is the payment as recorded (never translated).")
        case .ownFile: return String(localized: "map.story.ownFile.approvalPayment", defaultValue: "An approval recorded in my file (payment: \(subject)).", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an approval of a payment belongs to the file. The argument is the payment as recorded (never translated).")
        }
    }

    static func approvalDecision(_ n: CaseNoun, subject: String) -> String {
        switch n {
        case .`case`: return String(localized: "map.story.case.approvalDecision", defaultValue: "An approval recorded in this case (decision: \(subject)).", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an approval of a decision belongs to the case. The argument is the decision as recorded (never translated).")
        case .matter: return String(localized: "map.story.matter.approvalDecision", defaultValue: "An approval recorded in this matter (decision: \(subject)).", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an approval of a decision belongs to the matter. The argument is the decision as recorded (never translated).")
        case .story: return String(localized: "map.story.story.approvalDecision", defaultValue: "An approval recorded in this story (decision: \(subject)).", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an approval of a decision belongs to the story. The argument is the decision as recorded (never translated).")
        case .project: return String(localized: "map.story.project.approvalDecision", defaultValue: "An approval recorded in this project (decision: \(subject)).", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an approval of a decision belongs to the project. The argument is the decision as recorded (never translated).")
        case .claim: return String(localized: "map.story.claim.approvalDecision", defaultValue: "An approval recorded in this claim (decision: \(subject)).", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an approval of a decision belongs to the claim. The argument is the decision as recorded (never translated).")
        case .engagement: return String(localized: "map.story.engagement.approvalDecision", defaultValue: "An approval recorded in this engagement (decision: \(subject)).", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an approval of a decision belongs to the engagement. The argument is the decision as recorded (never translated).")
        case .researchCase: return String(localized: "map.story.researchCase.approvalDecision", defaultValue: "An approval recorded in this research case (decision: \(subject)).", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an approval of a decision belongs to the research case. The argument is the decision as recorded (never translated).")
        case .ownFile: return String(localized: "map.story.ownFile.approvalDecision", defaultValue: "An approval recorded in my file (decision: \(subject)).", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an approval of a decision belongs to the file. The argument is the decision as recorded (never translated).")
        }
    }

    static func sameNameState(_ n: CaseNoun) -> String {
        switch n {
        case .`case`: return String(localized: "map.story.case.sameNameState", defaultValue: "Same name only — not evidence that the approver is this case person", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a pairing of an approver with a person of the case who has the same name.")
        case .matter: return String(localized: "map.story.matter.sameNameState", defaultValue: "Same name only — not evidence that the approver is this matter person", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a pairing of an approver with a person of the matter who has the same name.")
        case .story: return String(localized: "map.story.story.sameNameState", defaultValue: "Same name only — not evidence that the approver is this story person", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a pairing of an approver with a person of the story who has the same name.")
        case .project: return String(localized: "map.story.project.sameNameState", defaultValue: "Same name only — not evidence that the approver is this project person", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a pairing of an approver with a person of the project who has the same name.")
        case .claim: return String(localized: "map.story.claim.sameNameState", defaultValue: "Same name only — not evidence that the approver is this claim person", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a pairing of an approver with a person of the claim who has the same name.")
        case .engagement: return String(localized: "map.story.engagement.sameNameState", defaultValue: "Same name only — not evidence that the approver is this engagement person", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a pairing of an approver with a person of the engagement who has the same name.")
        case .researchCase: return String(localized: "map.story.researchCase.sameNameState", defaultValue: "Same name only — not evidence that the approver is this research case person", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a pairing of an approver with a person of the research case who has the same name.")
        case .ownFile: return String(localized: "map.story.ownFile.sameNameState", defaultValue: "Same name only — not evidence that the approver is this person in my file", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a pairing of an approver with a person of the file who has the same name.")
        }
    }

    static func sameNameBasis(_ n: CaseNoun, name: String) -> String {
        switch n {
        case .`case`: return String(localized: "map.story.case.sameNameBasis", defaultValue: "The approver is named “\(name)”, the same name as this case person. A name alone does not make them the same person.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an approver is paired with a person of the case. The argument is the approver's name as the source writes it (never translated).")
        case .matter: return String(localized: "map.story.matter.sameNameBasis", defaultValue: "The approver is named “\(name)”, the same name as this matter person. A name alone does not make them the same person.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an approver is paired with a person of the matter. The argument is the approver's name as the source writes it (never translated).")
        case .story: return String(localized: "map.story.story.sameNameBasis", defaultValue: "The approver is named “\(name)”, the same name as this story person. A name alone does not make them the same person.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an approver is paired with a person of the story. The argument is the approver's name as the source writes it (never translated).")
        case .project: return String(localized: "map.story.project.sameNameBasis", defaultValue: "The approver is named “\(name)”, the same name as this project person. A name alone does not make them the same person.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an approver is paired with a person of the project. The argument is the approver's name as the source writes it (never translated).")
        case .claim: return String(localized: "map.story.claim.sameNameBasis", defaultValue: "The approver is named “\(name)”, the same name as this claim person. A name alone does not make them the same person.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an approver is paired with a person of the claim. The argument is the approver's name as the source writes it (never translated).")
        case .engagement: return String(localized: "map.story.engagement.sameNameBasis", defaultValue: "The approver is named “\(name)”, the same name as this engagement person. A name alone does not make them the same person.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an approver is paired with a person of the engagement. The argument is the approver's name as the source writes it (never translated).")
        case .researchCase: return String(localized: "map.story.researchCase.sameNameBasis", defaultValue: "The approver is named “\(name)”, the same name as this research case person. A name alone does not make them the same person.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an approver is paired with a person of the research case. The argument is the approver's name as the source writes it (never translated).")
        case .ownFile: return String(localized: "map.story.ownFile.sameNameBasis", defaultValue: "The approver is named “\(name)”, the same name as this person in my file. A name alone does not make them the same person.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an approver is paired with a person of the file. The argument is the approver's name as the source writes it (never translated).")
        }
    }

    static func mentions(_ n: CaseNoun, count: Int, words: String) -> String {
        switch n {
        case .`case`: return String(localized: "map.story.case.mentions", defaultValue: "Named \(count) times in the document, as \(words); this case person is linked to that name. Being named is not evidence of anything else.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a document's line to a person of the case exists. The number is how often the document names them; the second argument is the names as written, in quotation marks (never translated). Plural forms.")
        case .matter: return String(localized: "map.story.matter.mentions", defaultValue: "Named \(count) times in the document, as \(words); this matter person is linked to that name. Being named is not evidence of anything else.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a document's line to a person of the matter exists. The number is how often the document names them; the second argument is the names as written, in quotation marks (never translated). Plural forms.")
        case .story: return String(localized: "map.story.story.mentions", defaultValue: "Named \(count) times in the document, as \(words); this story person is linked to that name. Being named is not evidence of anything else.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a document's line to a person of the story exists. The number is how often the document names them; the second argument is the names as written, in quotation marks (never translated). Plural forms.")
        case .project: return String(localized: "map.story.project.mentions", defaultValue: "Named \(count) times in the document, as \(words); this project person is linked to that name. Being named is not evidence of anything else.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a document's line to a person of the project exists. The number is how often the document names them; the second argument is the names as written, in quotation marks (never translated). Plural forms.")
        case .claim: return String(localized: "map.story.claim.mentions", defaultValue: "Named \(count) times in the document, as \(words); this claim person is linked to that name. Being named is not evidence of anything else.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a document's line to a person of the claim exists. The number is how often the document names them; the second argument is the names as written, in quotation marks (never translated). Plural forms.")
        case .engagement: return String(localized: "map.story.engagement.mentions", defaultValue: "Named \(count) times in the document, as \(words); this engagement person is linked to that name. Being named is not evidence of anything else.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a document's line to a person of the engagement exists. The number is how often the document names them; the second argument is the names as written, in quotation marks (never translated). Plural forms.")
        case .researchCase: return String(localized: "map.story.researchCase.mentions", defaultValue: "Named \(count) times in the document, as \(words); this research case person is linked to that name. Being named is not evidence of anything else.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a document's line to a person of the research case exists. The number is how often the document names them; the second argument is the names as written, in quotation marks (never translated). Plural forms.")
        case .ownFile: return String(localized: "map.story.ownFile.mentions", defaultValue: "Named \(count) times in the document, as \(words); this person in my file is linked to that name. Being named is not evidence of anything else.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a document's line to a person of the file exists. The number is how often the document names them; the second argument is the names as written, in quotation marks (never translated). Plural forms.")
        }
    }

    static func emails(_ n: CaseNoun, count: Int) -> String {
        switch n {
        case .`case`: return String(localized: "map.story.case.emails", defaultValue: "\(count) messages in this case from one to the other (From to To or Cc). Blind copies are never shown.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why an email line between two people of the case exists; the number is how many messages. Plural forms.")
        case .matter: return String(localized: "map.story.matter.emails", defaultValue: "\(count) messages in this matter from one to the other (From to To or Cc). Blind copies are never shown.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why an email line between two people of the matter exists; the number is how many messages. Plural forms.")
        case .story: return String(localized: "map.story.story.emails", defaultValue: "\(count) messages in this story from one to the other (From to To or Cc). Blind copies are never shown.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why an email line between two people of the story exists; the number is how many messages. Plural forms.")
        case .project: return String(localized: "map.story.project.emails", defaultValue: "\(count) messages in this project from one to the other (From to To or Cc). Blind copies are never shown.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why an email line between two people of the project exists; the number is how many messages. Plural forms.")
        case .claim: return String(localized: "map.story.claim.emails", defaultValue: "\(count) messages in this claim from one to the other (From to To or Cc). Blind copies are never shown.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why an email line between two people of the claim exists; the number is how many messages. Plural forms.")
        case .engagement: return String(localized: "map.story.engagement.emails", defaultValue: "\(count) messages in this engagement from one to the other (From to To or Cc). Blind copies are never shown.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why an email line between two people of the engagement exists; the number is how many messages. Plural forms.")
        case .researchCase: return String(localized: "map.story.researchCase.emails", defaultValue: "\(count) messages in this research case from one to the other (From to To or Cc). Blind copies are never shown.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why an email line between two people of the research case exists; the number is how many messages. Plural forms.")
        case .ownFile: return String(localized: "map.story.ownFile.emails", defaultValue: "\(count) messages in my file from one to the other (From to To or Cc). Blind copies are never shown.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why an email line between two people of the file exists; the number is how many messages. Plural forms.")
        }
    }

    static func namedInDocs(_ n: CaseNoun, count: Int) -> String {
        switch n {
        case .`case`: return String(localized: "map.story.case.namedInDocs", defaultValue: "Named in \(count) documents of this case.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: summary of a name found in the documents: in how many documents of the case it is named. Plural forms.")
        case .matter: return String(localized: "map.story.matter.namedInDocs", defaultValue: "Named in \(count) documents of this matter.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: summary of a name found in the documents: in how many documents of the matter it is named. Plural forms.")
        case .story: return String(localized: "map.story.story.namedInDocs", defaultValue: "Named in \(count) documents of this story.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: summary of a name found in the documents: in how many documents of the story it is named. Plural forms.")
        case .project: return String(localized: "map.story.project.namedInDocs", defaultValue: "Named in \(count) documents of this project.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: summary of a name found in the documents: in how many documents of the project it is named. Plural forms.")
        case .claim: return String(localized: "map.story.claim.namedInDocs", defaultValue: "Named in \(count) documents of this claim.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: summary of a name found in the documents: in how many documents of the claim it is named. Plural forms.")
        case .engagement: return String(localized: "map.story.engagement.namedInDocs", defaultValue: "Named in \(count) documents of this engagement.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: summary of a name found in the documents: in how many documents of the engagement it is named. Plural forms.")
        case .researchCase: return String(localized: "map.story.researchCase.namedInDocs", defaultValue: "Named in \(count) documents of this research case.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: summary of a name found in the documents: in how many documents of the research case it is named. Plural forms.")
        case .ownFile: return String(localized: "map.story.ownFile.namedInDocs", defaultValue: "Named in \(count) documents of my file.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: summary of a name found in the documents: in how many documents of the file it is named. Plural forms.")
        }
    }

    static func sameNameTail(_ n: CaseNoun) -> String {
        switch n {
        case .`case`: return String(localized: "map.story.case.sameNameTail", defaultValue: "A person of this case has the same name; a name alone does not make them the same person.", table: "Shell", bundle: L10n.bundle, comment: "Case map: added to a found name's summary when a person of the case has the same name.")
        case .matter: return String(localized: "map.story.matter.sameNameTail", defaultValue: "A person of this matter has the same name; a name alone does not make them the same person.", table: "Shell", bundle: L10n.bundle, comment: "Case map: added to a found name's summary when a person of the matter has the same name.")
        case .story: return String(localized: "map.story.story.sameNameTail", defaultValue: "A person of this story has the same name; a name alone does not make them the same person.", table: "Shell", bundle: L10n.bundle, comment: "Case map: added to a found name's summary when a person of the story has the same name.")
        case .project: return String(localized: "map.story.project.sameNameTail", defaultValue: "A person of this project has the same name; a name alone does not make them the same person.", table: "Shell", bundle: L10n.bundle, comment: "Case map: added to a found name's summary when a person of the project has the same name.")
        case .claim: return String(localized: "map.story.claim.sameNameTail", defaultValue: "A person of this claim has the same name; a name alone does not make them the same person.", table: "Shell", bundle: L10n.bundle, comment: "Case map: added to a found name's summary when a person of the claim has the same name.")
        case .engagement: return String(localized: "map.story.engagement.sameNameTail", defaultValue: "A person of this engagement has the same name; a name alone does not make them the same person.", table: "Shell", bundle: L10n.bundle, comment: "Case map: added to a found name's summary when a person of the engagement has the same name.")
        case .researchCase: return String(localized: "map.story.researchCase.sameNameTail", defaultValue: "A person of this research case has the same name; a name alone does not make them the same person.", table: "Shell", bundle: L10n.bundle, comment: "Case map: added to a found name's summary when a person of the research case has the same name.")
        case .ownFile: return String(localized: "map.story.ownFile.sameNameTail", defaultValue: "A person of my file has the same name; a name alone does not make them the same person.", table: "Shell", bundle: L10n.bundle, comment: "Case map: added to a found name's summary when a person of the file has the same name.")
        }
    }

    static func foundMention(_ n: CaseNoun, count: Int, surface: String) -> String {
        switch n {
        case .`case`: return String(localized: "map.story.case.foundMention", defaultValue: "Named \(count) times in the document, as “\(surface)”. Not a person of this case.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a document's line to a found name exists. The number is how often; the argument is the name as written (never translated). Plural forms.")
        case .matter: return String(localized: "map.story.matter.foundMention", defaultValue: "Named \(count) times in the document, as “\(surface)”. Not a person of this matter.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a document's line to a found name exists. The number is how often; the argument is the name as written (never translated). Plural forms.")
        case .story: return String(localized: "map.story.story.foundMention", defaultValue: "Named \(count) times in the document, as “\(surface)”. Not a person of this story.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a document's line to a found name exists. The number is how often; the argument is the name as written (never translated). Plural forms.")
        case .project: return String(localized: "map.story.project.foundMention", defaultValue: "Named \(count) times in the document, as “\(surface)”. Not a person of this project.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a document's line to a found name exists. The number is how often; the argument is the name as written (never translated). Plural forms.")
        case .claim: return String(localized: "map.story.claim.foundMention", defaultValue: "Named \(count) times in the document, as “\(surface)”. Not a person of this claim.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a document's line to a found name exists. The number is how often; the argument is the name as written (never translated). Plural forms.")
        case .engagement: return String(localized: "map.story.engagement.foundMention", defaultValue: "Named \(count) times in the document, as “\(surface)”. Not a person of this engagement.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a document's line to a found name exists. The number is how often; the argument is the name as written (never translated). Plural forms.")
        case .researchCase: return String(localized: "map.story.researchCase.foundMention", defaultValue: "Named \(count) times in the document, as “\(surface)”. Not a person of this research case.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a document's line to a found name exists. The number is how often; the argument is the name as written (never translated). Plural forms.")
        case .ownFile: return String(localized: "map.story.ownFile.foundMention", defaultValue: "Named \(count) times in the document, as “\(surface)”. Not a person of my file.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a document's line to a found name exists. The number is how often; the argument is the name as written (never translated). Plural forms.")
        }
    }

    /// "Named 3 times in all." (follows namedInDocs; no noun).
    static func mentionsInAll(_ count: Int) -> String {
        String(localized: "map.story.mentionsInAll", defaultValue: "Named \(count) times in all.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: summary of a name found in the documents, after the sentence that says in how many documents: how often it is named in all. Plural forms.")
    }

    /// The sentence quoting a document's verb (CaseMapStoryRules.verb(forRelationship:)), one whole sentence per verb.
    static func related(_ verb: String, count: Int) -> String? {
        switch verb {
        case "works with": return String(localized: "map.story.related.worksWith", defaultValue: "The document states that one works with the other (\(count) times). What a document states is not checked here.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a line between two people exists — a document states that one works with the other; the number is how many times. Plural forms.")
        case "sent to": return String(localized: "map.story.related.sent", defaultValue: "The document states that one sent to the other (\(count) times). What a document states is not checked here.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a line between two people exists — a document states that one sent to the other; the number is how many times. Plural forms.")
        case "received from": return String(localized: "map.story.related.received", defaultValue: "The document states that one received from the other (\(count) times). What a document states is not checked here.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a line between two people exists — a document states that one received from the other; the number is how many times. Plural forms.")
        case "paid": return String(localized: "map.story.related.paid", defaultValue: "The document states that one paid the other (\(count) times). What a document states is not checked here.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a line between two people exists — a document states that one paid the other; the number is how many times. Plural forms.")
        case "contracted with": return String(localized: "map.story.related.contracted", defaultValue: "The document states that one contracted with the other (\(count) times). What a document states is not checked here.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a line between two people exists — a document states that one contracted with the other; the number is how many times. Plural forms.")
        case "part of": return String(localized: "map.story.related.partOf", defaultValue: "The document states that one part of the other (\(count) times). What a document states is not checked here.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a line between two people exists — a document states that one part of the other; the number is how many times. Plural forms.")
        case "owns": return String(localized: "map.story.related.owns", defaultValue: "The document states that one owns the other (\(count) times). What a document states is not checked here.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a line between two people exists — a document states that one owns the other; the number is how many times. Plural forms.")
        case "manages": return String(localized: "map.story.related.manages", defaultValue: "The document states that one manages the other (\(count) times). What a document states is not checked here.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a line between two people exists — a document states that one manages the other; the number is how many times. Plural forms.")
        case "reports to": return String(localized: "map.story.related.reportsTo", defaultValue: "The document states that one reports to the other (\(count) times). What a document states is not checked here.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a line between two people exists — a document states that one reports to the other; the number is how many times. Plural forms.")
        case "emailed": return String(localized: "map.story.related.emailed", defaultValue: "The document states that one emailed the other (\(count) times). What a document states is not checked here.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a line between two people exists — a document states that one emailed the other; the number is how many times. Plural forms.")
        case "affiliated with": return String(localized: "map.story.related.affiliated", defaultValue: "The document states that one affiliated with the other (\(count) times). What a document states is not checked here.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a line between two people exists — a document states that one affiliated with the other; the number is how many times. Plural forms.")
        case "related to": return String(localized: "map.story.related.other", defaultValue: "The document states that one related to the other (\(count) times). What a document states is not checked here.", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Case map: why a line between two people exists — a document states that one related to the other; the number is how many times. Plural forms.")
        default: return nil
        }
    }

    // MARK: - Recognising the recorded English (CaseMapStoryRules' sentences, always with "this case")

    /// The recorded sentence in the profession's word and the interface language; nil when `s` is not one of them.
    static func line(_ s: String, _ n: CaseNoun) -> String? {
        switch s {
        case CaseMapStoryRules.belongsText: return belongs(n)
        case CaseMapStoryRules.foundText: return found(n)
        case "Recorded in this case's file as a hypothesis. A working idea, not a finding.": return hypothesis(n)
        case "Recorded in this case's file as a lead. A working idea, not a finding.": return lead(n)
        case "Work of this case; no question is named for it yet.": return task(n)
        case "Same name only — not evidence that the approver is this case person": return sameNameState(n)
        default: break
        }
        return withValues(s, n)
    }

    static func withValues(_ s: String, _ n: CaseNoun) -> String? {
        if let m = match(#"^(.+) is recorded in this case's file\. Belonging to the case says nothing about whether it is true\.$"#, s) {
            return allegation(n, label: m[0])
        }
        if let m = match(#"^An approval recorded in this case \(payment: (.*)\)\.$"#, s) { return approvalPayment(n, subject: m[0]) }
        if let m = match(#"^An approval recorded in this case \(decision: (.*)\)\.$"#, s) { return approvalDecision(n, subject: m[0]) }
        if let m = match(#"^The approver is named “(.*)”, the same name as this case person\. A name alone does not make them the same person\.$"#, s) {
            return sameNameBasis(n, name: m[0])
        }
        if let m = match(#"^The document names (.+) (\d+) time\(s\); this case person is linked to that name\. Being named is not evidence of anything else\.$"#, s),
           let c = Int(m[1]) {
            return mentions(n, count: c, words: m[0])
        }
        if let m = match(#"^(\d+) message\(s\) in this case from one to the other \(From to To or Cc\)\. Blind copies are never shown\.$"#, s), let c = Int(m[0]) {
            return emails(n, count: c)
        }
        if let m = match(#"^The document names “(.*)” (\d+) time\(s\)\. Not a person of this case\.$"#, s), let c = Int(m[1]) {
            return foundMention(n, count: c, surface: m[0])
        }
        if let m = match(#"^The document states that one (.+) the other \((\d+) time\(s\)\)\. What a document states is not checked here\.$"#, s), let c = Int(m[1]) {
            return related(m[0], count: c)
        }
        return namedIn(s, n)
    }

    /// "Named in 2 document(s) of this case, 3 time(s)." (+ the same-name sentence): whole sentences, each with its own count.
    static func namedIn(_ s: String, _ n: CaseNoun) -> String? {
        let tail = " A person of this case has the same name; a name alone does not make them the same person."
        let same = s.hasSuffix(tail)
        let head = same ? String(s.dropLast(tail.count)) : s
        guard let m = match(#"^Named in (\d+) document\(s\) of this case, (\d+) time\(s\)\.$"#, head), let docs = Int(m[0]), let times = Int(m[1]) else {
            return nil
        }
        var parts = [namedInDocs(n, count: docs), mentionsInAll(times)]
        if same { parts.append(sameNameTail(n)) }
        return joined(parts)
    }

    /// Sentences one after another: a space, except after a full-width full stop (Chinese, Japanese).
    static func joined(_ parts: [String]) -> String {
        var out = ""
        for p in parts {
            if !out.isEmpty && !out.hasSuffix("。") { out += " " }
            out += p
        }
        return out
    }

    /// The captured groups when the whole text matches; nil otherwise.
    static func match(_ pattern: String, _ s: String) -> [String]? {
        guard let rx = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = s as NSString
        guard let m = rx.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        var out: [String] = []
        for i in 1..<max(m.numberOfRanges, 1) {
            let r = m.range(at: i)
            out.append(r.location == NSNotFound ? "" : ns.substring(with: r))
        }
        return out
    }
}
