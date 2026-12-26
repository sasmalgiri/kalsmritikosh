//
//  CaseReportWords.swift
//  Kalsmritikosh
//
//  Export language (CS5 follow-up) — the case report's enumerated words (stage, severity, triage decision, how a matter
//  arrived, evidence stance, the passage check, a carried item's review state) in the report's own language
//  (`CaseReportText`: the export language while issued, English otherwise). The English is each type's own `label`, so
//  a report that is not issued reads exactly as before.
//

import Foundation

nonisolated enum CaseReportWords {
    static func stage(_ s: CaseStage) -> String {
        switch s {
        case .intake: return CaseReportText.text("report.stage.intake", "Intake")
        case .triage: return CaseReportText.text("report.stage.triage", "Triage")
        case .open: return CaseReportText.text("report.stage.open", "Open")
        case .inProgress: return CaseReportText.text("report.stage.inProgress", "In progress")
        case .onHold: return CaseReportText.text("report.stage.onHold", "On hold")
        case .findings: return CaseReportText.text("report.stage.findings", "Findings")
        case .closed: return CaseReportText.text("report.stage.closed", "Closed")
        case .declined: return CaseReportText.text("report.stage.declined", "Declined")
        case .referred: return CaseReportText.text("report.stage.referred", "Referred")
        }
    }

    static func severity(_ s: CaseSeverity) -> String {
        switch s {
        case .low: return CaseReportText.text("report.severity.low", "Low")
        case .medium: return CaseReportText.text("report.severity.medium", "Medium")
        case .high: return CaseReportText.text("report.severity.high", "High")
        case .critical: return CaseReportText.text("report.severity.critical", "Critical")
        }
    }

    static func triage(_ d: CaseTriageDecision) -> String {
        switch d {
        case .accept: return CaseReportText.text("report.triage.accept", "Accept")
        case .decline: return CaseReportText.text("report.triage.decline", "Decline")
        case .refer: return CaseReportText.text("report.triage.refer", "Refer")
        }
    }

    static func channel(_ c: CaseIntakeChannel) -> String {
        switch c {
        case .hotline: return CaseReportText.text("report.channel.hotline", "Hotline")
        case .email: return CaseReportText.text("report.channel.email", "Email")
        case .web: return CaseReportText.text("report.channel.web", "Web form")
        case .referral: return CaseReportText.text("report.channel.referral", "Referral")
        case .walkIn: return CaseReportText.text("report.channel.walkIn", "In person")
        case .letter: return CaseReportText.text("report.channel.letter", "Letter")
        case .audit: return CaseReportText.text("report.channel.audit", "Audit finding")
        case .media: return CaseReportText.text("report.channel.media", "Media report")
        case .selfInitiated: return CaseReportText.text("report.channel.selfInitiated", "Self-initiated")
        case .other: return CaseReportText.text("report.channel.other", "Other")
        }
    }

    static func stance(_ s: GridStance) -> String {
        switch s {
        case .supports: return CaseReportText.text("report.stance.supports", "Supports")
        case .contradicts: return CaseReportText.text("report.stance.contradicts", "Contradicts")
        case .neutral: return CaseReportText.text("report.stance.neutral", "Neutral")
        }
    }

    /// The app's check beside a quotation. An unverified link's reason is the verifier's own record and stays as recorded.
    static func support(_ s: CaseEvidenceSupport) -> String {
        switch s {
        case .documentary: return CaseReportText.text("report.support.documentary", "verified passage")
        case .exhibit(let n): return CaseReportText.format("report.support.exhibit", "exhibit %@", n)
        case .note: return CaseReportText.text("report.support.note", "investigator's note")
        case .unverified(let why): return CaseReportText.format("report.support.unverified", "unverified — %@", why)
        }
    }

    static func carried(_ r: CarriedReviewState) -> String {
        switch r {
        case .accepted: return CaseReportText.text("report.carried.accepted", "accepted on review")
        case .completed: return CaseReportText.text("report.carried.completed", "completed result")
        case .undecided: return CaseReportText.text("report.carried.undecided", "provisional — not yet decided on review")
        case .rejected: return CaseReportText.text("report.carried.rejected", "rejected on review")
        }
    }

    // MARK: Export language, part 2 (people, interviews, marks, coverage, chronology, the footer's zone line)

    static func personRole(_ r: CasePersonRole) -> String {
        switch r {
        case .subject: return CaseReportText.text("report.role.subject", "Subject (no wrongdoing implied)")
        case .witness: return CaseReportText.text("report.role.witness", "Witness")
        case .complainant: return CaseReportText.text("report.role.complainant", "Complainant")
        case .custodian: return CaseReportText.text("report.role.custodian", "Custodian")
        case .other: return CaseReportText.text("report.role.other", "Other")
        }
    }

    static func interviewStatus(_ st: InterviewStatus) -> String {
        switch st {
        case .planned: return CaseReportText.text("report.interview.planned", "Planned")
        case .scheduled: return CaseReportText.text("report.interview.scheduled", "Scheduled")
        case .held: return CaseReportText.text("report.interview.held", "Held")
        case .summarised: return CaseReportText.text("report.interview.summarised", "Summarised")
        case .attested: return CaseReportText.text("report.interview.attested", "Attested")
        case .cancelled: return CaseReportText.text("report.interview.cancelled", "Cancelled")
        }
    }

    static func credibilityFactor(_ f: CredibilityFactor) -> String {
        switch f {
        case .consistency: return CaseReportText.text("report.credibility.consistency", "Consistency")
        case .corroboration: return CaseReportText.text("report.credibility.corroboration", "Corroboration")
        case .plausibility: return CaseReportText.text("report.credibility.plausibility", "Plausibility")
        case .motive: return CaseReportText.text("report.credibility.motive", "Motive")
        case .demeanour: return CaseReportText.text("report.credibility.demeanour", "Demeanour")
        }
    }

    static func credibilityAssessment(_ a: CredibilityAssessment) -> String {
        switch a {
        case .supports: return CaseReportText.text("report.credibility.supports", "Supports")
        case .neutral: return CaseReportText.text("report.credibility.neutral", "Neutral")
        case .undermines: return CaseReportText.text("report.credibility.undermines", "Undermines")
        }
    }

    static func requestStatus(_ st: EvidenceRequestStatus) -> String {
        switch st {
        case .open: return CaseReportText.text("report.request.open", "Open")
        case .confirmed: return CaseReportText.text("report.request.confirmed", "To pursue")
        case .partial: return CaseReportText.text("report.request.partial", "Partly provided")
        case .refused: return CaseReportText.text("report.request.refused", "Refused")
        case .unobtainable: return CaseReportText.text("report.request.unobtainable", "Cannot be obtained")
        case .fulfilled: return CaseReportText.text("report.request.fulfilled", "Fulfilled")
        case .cancelled: return CaseReportText.text("report.request.cancelled", "Cancelled")
        }
    }

    static func conflictResult(_ r: ConflictCheckResult) -> String {
        switch r {
        case .clear: return CaseReportText.text("report.conflictCheck.clear", "clear")
        case .conflict: return CaseReportText.text("report.conflictCheck.conflict", "conflict")
        case .waived: return CaseReportText.text("report.conflictCheck.waived", "waived")
        }
    }

    /// CaseAutoFillMark.pending in the report's language (the English is the mark itself).
    static var autoFillPending: String {
        CaseReportText.text("report.autofill.pending", "Auto-filled · quote checked · not reviewed")
    }

    /// A person's verification beside the machine check (CaseFactMark.reportLabel in the report's language).
    static func factMark(_ m: CaseFactMark) -> String {
        switch m {
        case .none: return CaseReportText.text("report.factMark.none", "Not verified by a person")
        case .verified(let by, let at):
            return CaseReportText.format("report.factMark.verified", "Verified by %1$@ on %2$@", by, CaseFileDocuments.d(at))
        case .earlierVersion(let by, let at):
            return CaseReportText.format("report.factMark.earlier", "Verified on an earlier version (by %1$@ on %2$@) — the entry has changed since; check again", by, CaseFileDocuments.d(at))
        case .withdrawn(let by, let at, let reason):
            return CaseReportText.format("report.factMark.withdrawn", "Not verified by a person (verification withdrawn by %1$@ on %2$@: %3$@)", by, CaseFileDocuments.d(at), reason)
        }
    }

    /// The footer's zone line (ExportDateStyle.zoneStatement in the report's language).
    static func zoneStatement(at date: Date, zone: TimeZone = .current) -> String {
        let off = ExportDateStyle.offset(date, zone: zone)
        let utc = "UTC" + (off == "Z" ? "+00:00" : off)
        return CaseReportText.format("report.zone.statement", "Dates and times are ISO 8601 with the zone stated (this export: %1$@, %2$@); a date without a time is written like %3$@.",
                                     zone.identifier, utc, ExportDateStyle.day(date, zone: zone))
    }

    /// What the chronology's order does not establish, and the time zone assumed (CaseChronologyArrangement.notes).
    static func chronologyNotes(_ a: CaseChronologyArrangement) -> [String] {
        var out: [String] = []
        if let zone = a.assumedZone {
            out.append(CaseReportText.format("report.chronology.zoneAssumed", "Dates without a recorded time zone are read in %@ (this Mac's time zone); entries with their own zone keep it.", zone))
        } else {
            out.append(CaseReportText.text("report.chronology.zoneOwn", "Every dated entry carries its own time zone."))
        }
        out.append(CaseReportText.text("report.chronology.orderAid", "The list is in order of each entry's earliest possible time. That is a reading aid, not evidence of the sequence."))
        for g in a.undetermined {
            let items = g.map { "“\($0.title)” (\($0.time.label()))" }.joined(separator: "; ")
            out.append(CaseReportText.format("report.chronology.undetermined", "Order cannot be determined from the recorded dates between: %@.", items))
        }
        if !a.unplaced.isEmpty {
            let items = a.unplaced.map { "“\($0.title)”" }.joined(separator: "; ")
            out.append(CaseReportText.format("report.chronology.unplaced", "Not placed (no usable date): %@.", items))
        }
        return out
    }

    /// A document's reading state and reason in the coverage section; a reason not known here stays as recorded.
    static func coverageReason(_ english: String) -> String {
        switch english {
        case "no reading record": return CaseReportText.text("report.coverage.reason.noRecord", "no reading record")
        case "kept, but no text could be read from it": return CaseReportText.text("report.coverage.reason.noText", "kept, but no text could be read from it")
        case "not read: the picture was skipped (it is very small, or text recognition is off for imports); use Read anyway":
            return CaseReportText.text("report.coverage.reason.skippedPicture", "not read: the picture was skipped (it is very small, or text recognition is off for imports); use Read anyway")
        case "waiting to be read": return CaseReportText.text("report.coverage.reason.waiting", "waiting to be read")
        case "password-protected": return CaseReportText.text("report.coverage.reason.password", "password-protected")
        case "the file is damaged": return CaseReportText.text("report.coverage.reason.damaged", "the file is damaged")
        case "unsupported file type": return CaseReportText.text("report.coverage.reason.unsupported", "unsupported file type")
        case "some pages could not be read (text recognition failed)": return CaseReportText.text("report.coverage.reason.somePages", "some pages could not be read (text recognition failed)")
        case "part of the recording was not transcribed": return CaseReportText.text("report.coverage.reason.partRecording", "part of the recording was not transcribed")
        case "too large to read in full": return CaseReportText.text("report.coverage.reason.tooLargeFull", "too large to read in full")
        case "part of the text could not be extracted": return CaseReportText.text("report.coverage.reason.partText", "part of the text could not be extracted")
        case "only part of it could be read": return CaseReportText.text("report.coverage.reason.onlyPart", "only part of it could be read")
        case "text recognition (OCR) failed": return CaseReportText.text("report.coverage.reason.ocr", "text recognition (OCR) failed")
        case "the recording could not be transcribed": return CaseReportText.text("report.coverage.reason.recording", "the recording could not be transcribed")
        case "too large": return CaseReportText.text("report.coverage.reason.tooLarge", "too large")
        case "reading failed": return CaseReportText.text("report.coverage.reason.failed", "reading failed")
        case "could not be taken out of the archive": return CaseReportText.text("report.coverage.reason.archive", "could not be taken out of the archive")
        case "beyond the archive limits": return CaseReportText.text("report.coverage.reason.limits", "beyond the archive limits")
        case "skipped for safety": return CaseReportText.text("report.coverage.reason.safety", "skipped for safety")
        case "not read": return CaseReportText.text("report.coverage.reason.notRead", "not read")
        default: return english
        }
    }
}
