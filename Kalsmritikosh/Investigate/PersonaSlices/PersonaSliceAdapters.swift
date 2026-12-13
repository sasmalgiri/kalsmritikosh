//
//  PersonaSliceAdapters.swift
//  Kalsmritikosh
//
//  CS5 — prior-file compatibility: a studio record saved before CS5 opens as the slice's work without losing what it
//  holds (its words, codes and meanings are carried over as they were saved).
//

import Foundation

nonisolated public extension WorkplaceProcessRecord {
    init(from wi: WorkplaceInvestigation, caseID: UUID) {
        self.init(caseID: caseID, title: wi.title, standard: wi.standardOfProof ?? .balanceOfProbabilities,
                  allegations: wi.allegations.map { a in
                      var r = WIAllegationResult(allegation: a.question, response: a.response ?? .notYetPut)
                      r.mitigation = a.contraryAndMitigation.flatMap { $0.isEmpty ? nil : $0 }
                      return r
                  })
        // Form standards §B3 — template parity: the studio's mandate, method and (when its mandate authorises them)
        // recommendations carry over to the complete report.
        mandate = wi.mandate.isEmpty ? nil : wi.mandate
        method = wi.methodologyNote.isEmpty ? nil : wi.methodologyNote
        let recs = wi.recommendations.map(\.text).filter { !$0.isEmpty }
        if !recs.isEmpty { recommendations = recs }
        if wi.recommendationsAuthorised, !wi.mandate.isEmpty { recommendationsAuthorisedBy = wi.mandate }
    }
}

nonisolated public extension ForensicScheduleRecord {
    init(from e: ForensicEngagement, caseID: UUID) {
        self.init(caseID: caseID, title: e.title, lines: e.schedule.map { t in
            FAScheduleLine(date: t.date, payee: t.payee, amountAsWritten: t.amount,
                           statedCurrency: (t.currency ?? "").isEmpty ? nil : t.currency, sourceRef: t.sourceDoc)
        })
    }
}

nonisolated public extension SIUReferralRecord {
    init(from r: SIUReferral, caseID: UUID, country: String?) {
        self.init(caseID: caseID, title: r.title, claimNumber: r.claimNumber,
                  origin: SIUReferralOrigin(originatingHandler: "", externalReportSource: nil, referredOn: "", scope: r.criteriaNote, response: nil),
                  scheme: .forCountry(country), claimStatusAsReported: nil)
        if let d = r.disposition { disposition = d }
    }
}

nonisolated public extension FactCheckStory {
    init(from m: FactCheckMemo, caseID: UUID) {
        let claims = m.claims.map { StoryClaim(wording: $0.text, status: $0.status, sourceIDs: []) }
        self.init(caseID: caseID, title: m.title, paragraphs: claims.map { StoryParagraph(text: $0.wording, claimIDs: [$0.id]) },
                  claims: claims, sources: [])
    }
}

nonisolated public extension GenealogyProofFile {
    init(from p: ProofArgument, caseID: UUID) {
        self.init(caseID: caseID, title: p.title, question: p.question)
        log = p.searches
        // Form standards §B8 — the studio's written elements carry across; its single "citations complete" tick does not
        // stand for per-assertion citations, so assertions start empty.
        var e = GenealogyProofElements()
        e.correlation = p.analysis; e.conclusion = p.conclusion
        proof = e
    }
}

nonisolated public extension PersonalDisputeRecord {
    init(from d: DisputeFile, caseID: UUID) {
        self.init(caseID: caseID, title: d.title, counterparty: d.counterparty, remedyRequested: d.remedy)
        externalReference = d.reference.isEmpty ? nil : d.reference
        documents = d.documents.map { HouseholdDocument(name: $0.name, member: d.myName, linkedToDispute: true) }
    }
}
