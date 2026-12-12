//
//  PersonaSliceText.swift
//  Kalsmritikosh
//
//  CS5 — the fixed words the nine slices' outputs share (looked up in the export language when issued).
//

import Foundation

public nonisolated enum PersonaSliceText {
    /// One decision's line under its title: who decided, who recorded it, the evidence of authority, when. Built in steps
    /// (CI 48696114102: the single concatenated expression in the view could not be type-checked in time).
    public static func decisionLine(_ d: PersonaDecision) -> String {
        var line: String = CaseContextText.text("slice.common.decidedBy", "decided by")
        line += " \(d.decidedBy) · "
        line += CaseContextText.text("slice.common.recordedBy", "recorded by")
        line += " \(d.recordedBy)"
        if let authority = d.authorityEvidence {
            line += " · "
            line += CaseContextText.text("slice.common.authority", "evidence of authority")
            line += ": \(authority)"
        }
        line += " · "
        line += d.at.formatted(date: .abbreviated, time: .shortened)
        return line
    }

    /// The decisions on a work: who decided, who recorded it and the evidence of authority, each kept apart.
    public static func decisions(_ ds: [PersonaDecision]) -> String {
        guard !ds.isEmpty else { return "\n_" + CaseContextText.text("slice.common.noDecision", "No decision recorded yet.") + "_\n" }
        var o = "\n## " + CaseContextText.text("slice.common.decisions", "Decisions") + "\n"
        for d in ds {
            o += "- " + kind(d.kind) + " — " + CaseContextText.text("slice.common.decidedBy", "decided by") + " \(d.decidedBy)"
            if d.recordedBy != d.decidedBy { o += "; " + CaseContextText.text("slice.common.recordedBy", "recorded by") + " \(d.recordedBy)" }
            if let a = d.authorityEvidence { o += "; " + CaseContextText.text("slice.common.authority", "evidence of authority") + ": \(a)" }
            o += " — \(d.reason)\n"
        }
        return o
    }

    public static func kind(_ k: PersonaDecision.Kind) -> String {
        switch k {
        case .approved: return CaseContextText.text("slice.common.approved", "Approved")
        case .returnedForRevision: return CaseContextText.text("slice.common.returned", "Returned for revision")
        case .refused: return CaseContextText.text("slice.common.refused", "Refused")
        case .decided: return CaseContextText.text("slice.common.decided", "Decided")
        }
    }
}
