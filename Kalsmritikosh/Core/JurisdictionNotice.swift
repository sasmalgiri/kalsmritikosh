//
//  JurisdictionNotice.swift
//  Kalsmritikosh
//
//  D-7 (completion instructions) — jurisdiction disclosure for the studios
//  whose templates cite a NAMED national instrument (FRCP, NAIC/NICB, ACAS/
//  EEOC, FTC Guides, GPS). The procedures are jurisdiction-neutral; the
//  citations are not — the user must adapt them locally and record an
//  authorized deviation for any rule that does not apply where they practise.
//
//  Deliberately a NEW file, not part of LegalNotice.swift: LegalNotice is one
//  of the eight CORE_FILES embedded into the generated standalone verifier
//  (scripts/generate-kalverify.sh), and these strings have no role in bundle
//  verification — keeping them here leaves kalverify.swift byte-identical.
//

import Foundation

public nonisolated enum JurisdictionNotice {
    /// Studio-level line naming the instrument a template follows.
    public static func studio(instrument: String) -> String {
        "This workflow follows \(instrument). The procedure is jurisdiction-neutral; the citation is not — adapt it to your jurisdiction, and record an authorized deviation for any rule that does not apply where you practise. The SOP register (Settings → Compliance Board) maps each workflow to US, UK/Commonwealth, EU, Indian and international equivalents."
    }

    /// One line printed on every studio hardcopy.
    public static let hardcopy =
        "Cited instruments are those named in this workflow (see the SOP register in the app). Procedures are jurisdiction-neutral; citations may need adapting locally. Any authorized deviation is recorded on the conformance certificate."

    // MARK: CS4 — the case's actual procedure

    /// The line for a CASE: for a case under a procedure pack, the pack itself — its edition, status, scope, sources and how
    /// it differs from the general workflow (CaseProcedureStatement); for the general workflow, the general wording. The
    /// live gate, the SOP handbook, the case report and the certificate all print this same line (in English on documents).
    public static func caseProcedure(_ proposal: CaseContextProposal, _ resolution: ProcedureResolution) -> String {
        CaseProcedureStatement.englishLine(proposal, resolution)
    }

    /// The hardcopy line for a case: its procedure line, then the studio's general wording when it runs the general workflow.
    public static func hardcopy(for proposal: CaseContextProposal, _ resolution: ProcedureResolution) -> String {
        resolution.isGeneral ? caseProcedure(proposal, resolution) + " " + hardcopy : caseProcedure(proposal, resolution)
    }
}
