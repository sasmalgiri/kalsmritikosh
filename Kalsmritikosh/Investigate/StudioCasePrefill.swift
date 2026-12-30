//
//  StudioCasePrefill.swift
//  Kalsmritikosh
//
//  A4 (investigation focus) — each persona studio filled from its case. Only EMPTY fields are
//  filled, so nothing the investigator wrote is overwritten; every filled field records the
//  evidence it came from (StudioDraft.swift). Judgement fields — findings, opinions, privilege
//  bases, credibility, conclusions — are never filled: they stay the investigator's.
//

import Foundation

// MARK: - Lawyer — privilege log

extension PrivilegeLog: CaseBackedStudio {
    public static var needsPrivilegedSources: Bool { true }
    /// Each logged document is described from the document itself.
    public static var mandatoryEvidence: [String] { ["entries.*.date", "entries.*.author", "entries.*.recipients", "entries.*.docType"] }

    public var gateValues: [String: String] {
        var v = ["caption": caption, "producingParty": producingParty, "requestingParty": requestingParty, "preparedBy": preparedBy]
        for e in entries {
            let k = "entries.\(e.id.uuidString)"
            v["\(k).date"] = e.date; v["\(k).docType"] = e.docType; v["\(k).author"] = e.author
            v["\(k).recipients"] = e.recipients; v["\(k).cc"] = e.cc
            v["\(k).description"] = e.descriptionText; v["\(k).bates"] = e.bates
        }
        return v
    }

    public mutating func prefill(from c: StudioCaseFacts) {
        var p = provenance ?? [:]
        StudioPrefill.recordSourceDigest(from: c, into: &p)
        let plaintiff = c.first(["plaintiff", "petitioner", "appellant", "claimant", "complainant"])
        let defendant = c.first(["defendant", "respondent", "appellee", "accused"])
        if let pl = plaintiff, let df = defendant {
            let docket = c.first(["casenumber", "docketnumber"])
            let cap = "\(pl.value) v. \(df.value)" + (docket.map { ", No. \($0.value)" } ?? "")
            StudioPrefill.set(&caption, path: "caption", value: cap, refs: pl.refs + df.refs + (docket?.refs ?? []), into: &p)
        }
        StudioPrefill.set(&producingParty, path: "producingParty", from: defendant, into: &p)
        StudioPrefill.set(&requestingParty, path: "requestingParty", from: plaintiff, into: &p)
        // One entry per case document not yet on the log: its type from the file, the document
        // as the source. Date, author, recipients, basis and description stay the lawyer's.
        let listed = StudioPrefill.ListedDocuments(rows: entries.map { ($0.id, $0.bates) }, list: "entries", field: "bates", provenance: p)
        for d in c.documents where !listed.contains(d) {
            var e = PLEntry()
            let ref = StudioEvidenceRef(sourceVersionID: d.sourceVersionID, objectID: d.objectID, quote: d.name)
            let k = "entries.\(e.id.uuidString)"
            e.docType = Self.documentType(d.name); p["\(k).docType"] = .fromCase(e.docType, [ref])
            e.bates = d.name; p["\(k).bates"] = .fromCase(e.bates, [ref])
            entries.append(e)
        }
        provenance = p
    }

    nonisolated static func documentType(_ name: String) -> String {
        switch (name as NSString).pathExtension.lowercased() {
        case "eml", "msg", "mbox", "emlx": return "Email"
        case "pdf": return "PDF document"
        case "doc", "docx", "rtf", "pages": return "Word-processor document"
        case "xls", "xlsx", "csv", "numbers": return "Spreadsheet"
        case "ppt", "pptx", "key": return "Presentation"
        case "txt", "md": return "Text note"
        case "png", "jpg", "jpeg", "heic", "tif", "tiff": return "Image"
        default: return "Document"
        }
    }
}

// MARK: - Compliance / HR — workplace investigation report

extension WorkplaceInvestigation: CaseBackedStudio {
    /// The documentary evidence register names real sources.
    public static var mandatoryEvidence: [String] { ["evidence.*.source"] }
    public var gateValues: [String: String] {
        var v = ["mandate": mandate, "investigator": investigator, "methodologyNote": methodologyNote, "submittedTo": submittedTo]
        for x in parties { v["parties.\(x.id.uuidString).name"] = x.name }
        for e in evidence {
            v["evidence.\(e.id.uuidString).description"] = e.descriptionText
            v["evidence.\(e.id.uuidString).source"] = e.source
            v["evidence.\(e.id.uuidString).date"] = e.date
        }
        return v
    }

    public mutating func prefill(from c: StudioCaseFacts) {
        var p = provenance ?? [:]
        StudioPrefill.recordSourceDigest(from: c, into: &p)
        let named = Set(parties.map { $0.name.lowercased() })
        let roles: [(fields: [String], role: WIPartyRole)] = [
            (["complainant", "claimant", "plaintiff", "victim"], .complainant),
            (["respondent", "accused", "defendant", "suspect"], .respondent),
            (["witness"], .witness)]
        for (fields, role) in roles {
            for v in c.all(fields) where !named.contains(v.value.lowercased()) {
                let party = WIParty(name: v.value, role: role)
                p["parties.\(party.id.uuidString).name"] = .fromCase(v.value, v.refs)
                parties.append(party)
            }
        }
        let considered = StudioPrefill.ListedDocuments(rows: evidence.map { ($0.id, $0.source) }, list: "evidence", field: "source", provenance: p)
        for d in c.documents where !considered.contains(d) {
            let e = WIEvidence(descriptionText: d.name, source: d.name, date: d.date.map(StudioPrefill.isoDay) ?? "")
            let ref = StudioEvidenceRef(sourceVersionID: d.sourceVersionID, objectID: d.objectID, quote: d.name)
            p["evidence.\(e.id.uuidString).description"] = .fromCase(e.descriptionText, [ref])
            p["evidence.\(e.id.uuidString).source"] = .fromCase(e.source, [ref])
            if !e.date.isEmpty { p["evidence.\(e.id.uuidString).date"] = .fromCase(e.date, [ref]) }
            evidence.append(e)
        }
        provenance = p
    }
}

// MARK: - SIU — referral

extension SIUReferral: CaseBackedStudio {
    /// Claim identifiers and the loss chronology come from the claim file.
    public static var mandatoryEvidence: [String] { ["claimNumber", "policyNumber", "chronology.*.date", "chronology.*.event"] }
    public var gateValues: [String: String] {
        var v = ["claimNumber": claimNumber, "insured": insured, "policyNumber": policyNumber, "lossDate": lossDate,
                 "lossType": lossType, "claimedAmount": claimedAmount, "investigator": investigator]
        for e in chronology {
            v["chronology.\(e.id.uuidString).date"] = e.date
            v["chronology.\(e.id.uuidString).event"] = e.event
            v["chronology.\(e.id.uuidString).source"] = e.source
        }
        return v
    }

    public mutating func prefill(from c: StudioCaseFacts) {
        var p = provenance ?? [:]
        StudioPrefill.recordSourceDigest(from: c, into: &p)
        StudioPrefill.set(&claimNumber, path: "claimNumber", from: c.first(["claimnumber", "claimno", "casenumber", "referencenumber"]), into: &p)
        StudioPrefill.set(&insured, path: "insured", from: c.first(["insured", "policyholder", "claimant"]), into: &p)
        StudioPrefill.set(&policyNumber, path: "policyNumber", from: c.first(["policynumber", "policyno"]), into: &p)
        StudioPrefill.set(&lossDate, path: "lossDate", from: c.first(["lossdate", "dateofloss", "incidentdate", "accidentdate", "eventdate"]), into: &p)
        StudioPrefill.set(&lossType, path: "lossType", from: c.first(["losstype", "claimtype", "coverage"]), into: &p)
        // Only an amount the case names as the claim: a repair estimate, cover limit or settlement offer is not the claimed
        // amount (nine-persona audit 2026-12-30), so a bare "amount" stays the investigator's to enter.
        StudioPrefill.set(&claimedAmount, path: "claimedAmount", from: c.first(["claimedamount", "claimamount", "amountclaimed"]), into: &p)
        // The chronology, from the case's dated events, each tied to its document — at most `chronologyBatch` a fill; the
        // rest are said (prefillShortfall) and the next fill adds them.
        for ev in pendingChronology(c).prefix(Self.chronologyBatch) {
            var row = SIUChronologyEvent()
            row.date = StudioPrefill.isoDay(ev.date); row.event = ev.title
            row.source = ev.refs.first?.quote.map { String($0.prefix(80)) } ?? "Case document"
            let k = "chronology.\(row.id.uuidString)"
            p["\(k).date"] = .fromCase(row.date, ev.refs); p["\(k).event"] = .fromCase(row.event, ev.refs)
            p["\(k).source"] = .fromCase(row.source, ev.refs)
            chronology.append(row)
        }
        provenance = p
    }

    static let chronologyBatch = 60

    /// The case's dated events not yet on the chronology, in date order. Two events with the same day and title from
    /// different documents are two rows (each is matched by its document, not by its words).
    func pendingChronology(_ c: StudioCaseFacts) -> [StudioCaseEvent] {
        var have = StudioPrefill.RowTally(chronology.map { row in
            let doc = provenance?["chronology.\(row.id.uuidString).event"]?.evidence.first?.objectID?.uuidString ?? ""
            return "\(row.date)|\(row.event)|\(doc)"
        })
        // A row typed by hand (no source document) still stands for its day and title.
        var typed = StudioPrefill.RowTally(chronology.filter { provenance?["chronology.\($0.id.uuidString).event"] == nil }
            .map { "\($0.date)|\($0.event)" })
        return c.events.filter { ev in
            let day = StudioPrefill.isoDay(ev.date)
            if have.take("\(day)|\(ev.title)|\(ev.refs.first?.objectID?.uuidString ?? "")") { return false }
            return !typed.take("\(day)|\(ev.title)")
        }
    }

    public func prefillShortfall(from c: StudioCaseFacts) -> [String] {
        let n = pendingChronology(c).count
        return n == 0 ? [] : ["\(n) more dated event(s) of the case are not on the chronology yet (at most \(Self.chronologyBatch) are added at a time) — Fill from case again adds the next ones."]
    }
}

// MARK: - Forensic accountant — materials + transaction schedule

extension ForensicEngagement: CaseBackedStudio {
    /// Every schedule line rests on a record: its date, amount and source document.
    public static var mandatoryEvidence: [String] { ["schedule.*.date", "schedule.*.amount", "schedule.*.sourceDoc"] }
    public var gateValues: [String: String] {
        var v = ["scope": scope, "preparedFor": preparedFor, "expert": expert, "qualifications": qualifications,
                 "methodJustification": methodJustification]
        for m in materials { v["materials.\(m.id.uuidString).description"] = m.descriptionText; v["materials.\(m.id.uuidString).source"] = m.source }
        for t in schedule {
            let k = "schedule.\(t.id.uuidString)"
            v["\(k).date"] = t.date; v["\(k).description"] = t.descriptionText; v["\(k).payer"] = t.payer
            v["\(k).payee"] = t.payee; v["\(k).amount"] = t.amount; v["\(k).account"] = t.account; v["\(k).sourceDoc"] = t.sourceDoc
        }
        return v
    }

    public mutating func prefill(from c: StudioCaseFacts) {
        var p = provenance ?? [:]
        StudioPrefill.recordSourceDigest(from: c, into: &p)
        // Materials relied on: the case's documents.
        let listed = StudioPrefill.ListedDocuments(rows: materials.map { ($0.id, $0.source) }, list: "materials", field: "source", provenance: p)
        for d in c.documents where !listed.contains(d) {
            var m = FAMaterial(); m.descriptionText = d.name; m.source = d.name
            let ref = StudioEvidenceRef(sourceVersionID: d.sourceVersionID, objectID: d.objectID, quote: d.name)
            p["materials.\(m.id.uuidString).description"] = .fromCase(m.descriptionText, [ref])
            p["materials.\(m.id.uuidString).source"] = .fromCase(m.source, [ref])
            materials.append(m)
        }
        // The schedule: each amount the case states, as a CANDIDATE (not yet a movement of money), with
        // the passage it comes from as the source document. A second prefill skips the same passage —
        // never a different passage that happens to state the same amount (final brief §3.4).
        let have = Set(schedule.compactMap(\.sourceKey))
        let cap = 200
        var added = 0
        for a in c.amounts {
            let ref = a.refs.first
            let key = [ref?.sourceVersionID?.uuidString ?? "", ref?.blockID?.uuidString ?? ref?.objectID?.uuidString ?? "",
                       ref?.quote.map { String($0.prefix(200)) } ?? a.label, a.value].joined(separator: "|")
            guard !have.contains(key) else { continue }
            guard added < cap else { added += 1; continue }
            added += 1
            var t = FATransaction()
            t.amount = a.value
            t.kind = .unclassified
            t.sourceKey = key
            t.currency = FAMoney.currency(of: a.value)
            t.descriptionText = a.refs.first?.quote.map { String($0.prefix(120)) } ?? a.label
            t.sourceDoc = a.refs.first?.quote.map { String($0.prefix(60)) } ?? "Case document"
            let k = "schedule.\(t.id.uuidString)"
            p["\(k).amount"] = .fromCase(t.amount, a.refs); p["\(k).description"] = .fromCase(t.descriptionText, a.refs)
            p["\(k).sourceDoc"] = .fromCase(t.sourceDoc, a.refs)
            schedule.append(t)
        }
        prefillNote = added > cap
            ? "The case states \(added) amounts not yet on the schedule; the first \(cap) were added as candidates. The rest are not shown here — the schedule is not exhaustive."
            : nil
        provenance = p
    }

    public func prefillShortfall(from facts: StudioCaseFacts) -> [String] { prefillNote.map { [$0] } ?? [] }
}

// MARK: - Journalist — fact-check memo

extension FactCheckMemo: CaseBackedStudio {
    public var gateValues: [String: String] {
        var v = ["premise": premise, "reporter": reporter, "editor": editor]
        for c in claims {
            v["claims.\(c.id.uuidString).text"] = c.text; v["claims.\(c.id.uuidString).sources"] = c.sources
            v["claims.\(c.id.uuidString).corroboration"] = c.corroboration
        }
        for r in replies {
            let k = "replies.\(r.id.uuidString)"
            v["\(k).subject"] = r.subject; v["\(k).claimSummary"] = r.claimSummary; v["\(k).response"] = r.response
        }
        return v
    }

    public mutating func prefill(from c: StudioCaseFacts) {
        var p = provenance ?? [:]
        StudioPrefill.recordSourceDigest(from: c, into: &p)
        // Claims to check: the case's dated events, each with the document it rests on. Whether a
        // claim is verified stays the journalist's call.
        for ev in pendingClaims(c).prefix(Self.claimBatch) {
            var claim = JClaim(text: ev.title)
            claim.sources = ev.refs.first?.quote.map { String($0.prefix(100)) } ?? "Case document"
            p["claims.\(claim.id.uuidString).text"] = .fromCase(claim.text, ev.refs)
            p["claims.\(claim.id.uuidString).sources"] = .fromCase(claim.sources, ev.refs)
            claims.append(claim)
        }
        // Right of reply: each named party the story is about.
        for party in pendingReplies(c).prefix(Self.replyBatch) {
            var r = ReplyEntry(); r.subject = party.value
            p["replies.\(r.id.uuidString).subject"] = .fromCase(r.subject, party.refs)
            replies.append(r)
        }
        provenance = p
    }

    static let claimBatch = 40
    static let replyBatch = 20

    /// The case's dated events not yet on the claim list. Two events with the same title (two "Payment made" on different
    /// days, or in different documents) are two claims: a filled claim is matched by its document and passage, a typed one
    /// by its words.
    func pendingClaims(_ c: StudioCaseFacts) -> [StudioCaseEvent] {
        func key(_ ref: StudioEvidenceRef?, _ title: String) -> String {
            "\(ref?.objectID?.uuidString ?? "")|\(ref?.quote ?? "")|\(title)"
        }
        var filled = StudioPrefill.RowTally(claims.compactMap { claim in
            provenance?["claims.\(claim.id.uuidString).text"].map { key($0.evidence.first, $0.prefilledValue ?? claim.text) }
        })
        var typed = StudioPrefill.RowTally(claims.filter { provenance?["claims.\($0.id.uuidString).text"] == nil }.map(\.text))
        return c.events.filter { ev in
            if filled.take(key(ev.refs.first, ev.title)) { return false }
            return !typed.take(ev.title)
        }
    }

    /// The case's named parties not yet asked for a reply (one entry per person, whatever the letter case).
    func pendingReplies(_ c: StudioCaseFacts) -> [StudioCaseValue] {
        let asked = Set(replies.map { $0.subject.lowercased() })
        return c.parties.filter { !asked.contains($0.value.lowercased()) }
    }

    public func prefillShortfall(from c: StudioCaseFacts) -> [String] {
        var out: [String] = []
        let claimsLeft = pendingClaims(c).count, repliesLeft = pendingReplies(c).count
        if claimsLeft > 0 {
            out.append("\(claimsLeft) more dated event(s) of the case are not on the claim list yet (at most \(Self.claimBatch) are added at a time) — Fill from case again adds the next ones.")
        }
        if repliesLeft > 0 {
            out.append("\(repliesLeft) more named part(ies) are not on the right-of-reply list yet (at most \(Self.replyBatch) are added at a time) — Fill from case again adds the next ones.")
        }
        return out
    }
}

// MARK: - Researcher — research appraisal

extension ResearchReview: CaseBackedStudio {
    public var gateValues: [String: String] {
        var v = ["question": question, "reviewer": reviewer, "synthesis": synthesis, "limitations": limitations]
        for s in studies {
            let k = "studies.\(s.id.uuidString)"
            v["\(k).study"] = s.study; v["\(k).design"] = s.design; v["\(k).sample"] = s.sample
            v["\(k).outcome"] = s.outcome; v["\(k).result"] = s.result; v["\(k).source"] = s.source
        }
        return v
    }

    public mutating func prefill(from c: StudioCaseFacts) {
        var p = provenance ?? [:]
        StudioPrefill.recordSourceDigest(from: c, into: &p)
        let have = StudioPrefill.ListedDocuments(rows: studies.map { ($0.id, $0.source) }, list: "studies", field: "source", provenance: p)
        for d in c.documents where !have.contains(d) {
            var s = RSStudy(); s.study = d.name; s.source = d.name
            let ref = StudioEvidenceRef(sourceVersionID: d.sourceVersionID, objectID: d.objectID, quote: d.name)
            p["studies.\(s.id.uuidString).study"] = .fromCase(s.study, [ref])
            p["studies.\(s.id.uuidString).source"] = .fromCase(s.source, [ref])
            studies.append(s)
        }
        provenance = p
    }
}

// MARK: - Genealogist — GPS proof argument

extension ProofArgument: CaseBackedStudio {
    public var gateValues: [String: String] {
        var v = ["question": question, "researcher": researcher, "analysis": analysis,
                 "conflictResolution": conflictResolution, "conclusion": conclusion]
        for s in searches {
            let k = "searches.\(s.id.uuidString)"
            v["\(k).date"] = s.date; v["\(k).repository"] = s.repository; v["\(k).source"] = s.source; v["\(k).result"] = s.result
        }
        return v
    }

    public mutating func prefill(from c: StudioCaseFacts) {
        var p = provenance ?? [:]
        StudioPrefill.recordSourceDigest(from: c, into: &p)
        // GPS 1 — the record searches: each case document is a source consulted. Where it was found
        // (the repository) and the result of each search (including a nil) are the researcher's to
        // state — the case doesn't say, so the field stays empty rather than carrying a made-up label.
        let have = StudioPrefill.ListedDocuments(rows: searches.map { ($0.id, $0.source) }, list: "searches", field: "source", provenance: p)
        for d in c.documents where !have.contains(d) {
            var s = GNSearch(); s.source = d.name
            let ref = StudioEvidenceRef(sourceVersionID: d.sourceVersionID, objectID: d.objectID, quote: d.name)
            p["searches.\(s.id.uuidString).source"] = .fromCase(s.source, [ref])
            searches.append(s)
        }
        provenance = p
    }
}

// MARK: - REASON-13 (audit 2026-12-08) — Request evidence from the Reasoning Studio

/// The Reasoning Studio's "Request evidence…": an evidence request of the analysis's case, through the same request service
/// the map uses, naming the problem the analysis frames as its question. The app sends nothing; the request is recorded.
public nonisolated enum StudioEvidenceRequest {
    /// The request's details: what is asked for, with the analysis's problem statement as its question. nil when blank.
    public static func details(asking: String, analysis rca: RootCauseAnalysis) -> EvidenceRequestDetails? {
        let what = asking.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !what.isEmpty else { return nil }
        let problem = rca.problemStatement.trimmingCharacters(in: .whitespacesAndNewlines)
        return EvidenceRequestDetails(description: what, question: problem.isEmpty ? "Reasoning: \(rca.title)" : problem)
    }

    /// Record the request in the case. Throws when the text is blank or the case refuses it.
    @discardableResult
    public static func raise(_ service: InvestigationAnalysisService, caseID: UUID, asking: String, analysis rca: RootCauseAnalysis,
                             actor: String, at date: Date = Date()) async throws -> EvidenceRequest {
        guard let d = details(asking: asking, analysis: rca) else { throw CaseFileError.blank("What is asked for") }
        return try await service.createEvidenceRequest(caseID: caseID, details: d, actor: actor, at: date)
    }
}
