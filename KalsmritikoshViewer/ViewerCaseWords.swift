//
//  ViewerCaseWords.swift
//  KalsmritikoshViewer
//
//  iOS completion 2026-12-13 S1 — the words the phone shows for the shared case identity (SyncCore/CaseDomain): each
//  profession's name and each assignment type, as ViewerText literals so the viewer's catalogue carries them (their
//  translations are the Mac's, copied into l10n/translations/Viewer/). Generated from CaseIdentity.swift and
//  WorkProfile.swift; an id this build does not know is shown as stored.
//

import Foundation
#if canImport(Kalsmritikosh)
@testable import Kalsmritikosh
#endif

nonisolated enum ViewerCaseWords {
    static func profession(_ id: String) -> String {
        switch id {
        case "investigator": return ViewerText.text("persona.investigator.title", "Investigator")
        case "lawyer": return ViewerText.text("persona.lawyer.title", "Lawyer or litigation support")
        case "journalist": return ViewerText.text("persona.journalist.title", "Journalist or fact-checker")
        case "researcher": return ViewerText.text("persona.researcher.title", "Researcher")
        case "siu": return ViewerText.text("persona.siu.title", "Insurance investigator (SIU)")
        case "forensicAccountant": return ViewerText.text("persona.forensicAccountant.title", "Forensic accountant")
        case "compliance": return ViewerText.text("persona.compliance.title", "Compliance or HR")
        case "genealogist": return ViewerText.text("persona.genealogist.title", "Genealogist")
        case "individual": return ViewerText.text("persona.individual.title", "Someone sorting out their own matter")
        case "contentCreator": return ViewerText.text("persona.contentCreator.title", "Writer or content creator")
        default: return id
        }
    }

    static func assignment(_ id: String?) -> String {
        switch id ?? "" {
        case "investigator.internal": return ViewerText.text("context.assignment.investigator.internal", "Internal investigation")
        case "investigator.incident": return ViewerText.text("context.assignment.investigator.incident", "Internal incident with remediation")
        case "investigator.policing": return ViewerText.text("context.assignment.investigator.policing", "Policing investigation")
        case "lawyer.litigation": return ViewerText.text("context.assignment.lawyer.litigation", "Litigation")
        case "lawyer.documentReview": return ViewerText.text("context.assignment.lawyer.documentReview", "Document review")
        case "lawyer.contractReview": return ViewerText.text("context.assignment.lawyer.contractReview", "Contract review")
        case "lawyer.advisory": return ViewerText.text("context.assignment.lawyer.advisory", "Advice")
        case "compliance.complaintInvestigation": return ViewerText.text("context.assignment.compliance.complaintInvestigation", "Complaint or grievance investigation")
        case "compliance.disciplinary": return ViewerText.text("context.assignment.compliance.disciplinary", "Disciplinary investigation")
        case "compliance.policyBreach": return ViewerText.text("context.assignment.compliance.policyBreach", "Policy breach")
        case "compliance.hearing": return ViewerText.text("context.assignment.compliance.hearing", "Hearing")
        case "compliance.appeal": return ViewerText.text("context.assignment.compliance.appeal", "Appeal")
        case "compliance.complianceReview": return ViewerText.text("context.assignment.compliance.complianceReview", "Specialist compliance review")
        case "compliance.endorsementReview": return ViewerText.text("context.assignment.compliance.endorsementReview", "Endorsement and disclosure review")
        case "forensicAccountant.investigativeAccounting": return ViewerText.text("context.assignment.forensicAccountant.investigativeAccounting", "Investigative accounting")
        case "forensicAccountant.damagesAnalysis": return ViewerText.text("context.assignment.forensicAccountant.damagesAnalysis", "Damages analysis")
        case "forensicAccountant.expertEngagement": return ViewerText.text("context.assignment.forensicAccountant.expertEngagement", "Expert engagement")
        case "siu.referralTriage": return ViewerText.text("context.assignment.siu.referralTriage", "Referral triage")
        case "siu.investigation": return ViewerText.text("context.assignment.siu.investigation", "SIU investigation")
        case "siu.formalExamination": return ViewerText.text("context.assignment.siu.formalExamination", "Formal examination")
        case "journalist.investigativeReporting": return ViewerText.text("context.assignment.journalist.investigativeReporting", "Investigative reporting")
        case "journalist.factChecking": return ViewerText.text("context.assignment.journalist.factChecking", "Fact-checking")
        case "journalist.dataReporting": return ViewerText.text("context.assignment.journalist.dataReporting", "Data reporting")
        case "researcher.archival": return ViewerText.text("context.assignment.researcher.archival", "Archival or historical research")
        case "researcher.reproducibility": return ViewerText.text("context.assignment.researcher.reproducibility", "Reproducibility study")
        case "researcher.researchIntegrity": return ViewerText.text("context.assignment.researcher.researchIntegrity", "Research integrity proceeding")
        case "genealogist.identity": return ViewerText.text("context.assignment.genealogist.identity", "Identity question")
        case "genealogist.relationship": return ViewerText.text("context.assignment.genealogist.relationship", "Relationship question")
        case "genealogist.event": return ViewerText.text("context.assignment.genealogist.event", "Event question")
        case "individual.dispute": return ViewerText.text("context.assignment.individual.dispute", "My own dispute")
        case "individual.refund": return ViewerText.text("context.assignment.individual.refund", "Get a refund")
        case "individual.application": return ViewerText.text("context.assignment.individual.application", "Track an application")
        case "individual.propertyPapers": return ViewerText.text("context.assignment.individual.propertyPapers", "Organise property papers")
        case "individual.emergencyBinder": return ViewerText.text("context.assignment.individual.emergencyBinder", "Prepare an emergency binder")
        case "contentCreator.researchPiece": return ViewerText.text("context.assignment.contentCreator.researchPiece", "Research for a piece")
        case "contentCreator.factCheck": return ViewerText.text("context.assignment.contentCreator.factCheck", "Fact-check a piece")
        case "": return ViewerText.text("context.assignment.none", "Assignment not stated")
        default: return id ?? ""
        }
    }
}
