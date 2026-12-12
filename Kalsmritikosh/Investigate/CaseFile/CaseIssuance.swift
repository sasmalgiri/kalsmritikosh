//
//  CaseIssuance.swift
//  Kalsmritikosh
//
//  CS5 (owner instructions 2026-12-10, Deep Engineering §7) — an issued output is FROZEN: its recipient, language,
//  template, paper and the reason for any deviation are chosen explicitly in the output dialog, resolved by default
//  from the deliverable and the case (its country and its procedure pack) — never from the Mac's region — and passed
//  as values into the renderers through every issuance entry point. The issued-output context (language, case/context
//  revision, procedure/template version, paper, source manifest and the existing receipt identity) is recorded with
//  the output (`CaseOutputManifest.issuance`).
//
//  Verification reads the bytes issued at the time against their recorded digest; an old report is never re-rendered
//  to verify it. A later translation is a new recorded artifact naming the output it translates.
//
//  Authored vs received: a report the app authored is an output (this file); a report received as evidence is a source
//  version whose bytes, text and heading hierarchy are kept as received (`CaseReceivedReport`).
//

import Foundation
import os

/// The file formats an authored output is issued in.
public nonisolated enum CaseIssuedFormat: String, Sendable, CaseIterable, Codable {
    case markdown = "md", pdf, docx
}

// MARK: - Recipient

public nonisolated enum CaseOutputRecipientKind: String, Sendable, Codable, CaseIterable, Identifiable {
    case internalFile, reviewer, client, court, regulator, employer, insurer, publicAudience, family, other
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .internalFile: return CaseContextText.text("issue.recipient.internalFile", "Internal file")
        case .reviewer: return CaseContextText.text("issue.recipient.reviewer", "Reviewer or supervisor")
        case .client: return CaseContextText.text("issue.recipient.client", "Client")
        case .court: return CaseContextText.text("issue.recipient.court", "Court or tribunal")
        case .regulator: return CaseContextText.text("issue.recipient.regulator", "Regulator or authority")
        case .employer: return CaseContextText.text("issue.recipient.employer", "Employer or decision-maker")
        case .insurer: return CaseContextText.text("issue.recipient.insurer", "Insurer or claims handler")
        case .publicAudience: return CaseContextText.text("issue.recipient.public", "The public (publication)")
        case .family: return CaseContextText.text("issue.recipient.family", "Family member or adviser")
        case .other: return CaseContextText.text("issue.recipient.other", "Someone else")
        }
    }
}

public nonisolated struct CaseOutputRecipient: Sendable, Codable, Equatable, Hashable {
    public var kind: CaseOutputRecipientKind
    /// The named person or body, as typed (kept literally; never translated).
    public var name: String?
    public init(kind: CaseOutputRecipientKind, name: String? = nil) {
        self.kind = kind
        self.name = name.flatMap { let t = $0.trimmingCharacters(in: .whitespacesAndNewlines); return t.isEmpty ? nil : t }
    }
}

// MARK: - The frozen context

/// Where a frozen value came from (shown in the dialog, recorded with the output).
public nonisolated enum CaseIssuanceSource: String, Sendable, Codable {
    /// The case's primary country.
    case caseCountry
    /// The case's pinned procedure pack.
    case procedurePack
    /// The deliverable's own default.
    case deliverable
    /// The person's export-language preference (Settings).
    case exportPreference
    /// The interface language at the time.
    case interface
    /// Chosen in the output dialog.
    case chosen
}

/// What an issued output was frozen with. Codable inside the output's manifest; optional fields so a record written by
/// this build still decodes in a later one.
public nonisolated struct CaseIssuanceContext: Sendable, Codable, Equatable {
    public var formatVersion = 1
    /// The deliverable / template id ("caseFileReport", "in.cl.chronology", "fa.schedule" …) and its version.
    public var templateID: String
    public var templateVersion: String
    public var recipient: CaseOutputRecipient
    /// The language the authored text is written in (AppLanguage raw value).
    public var language: String
    public var languageSource: CaseIssuanceSource
    /// The interface language when it was issued (informational).
    public var interfaceLanguage: String
    public var paper: String
    public var paperSource: CaseIssuanceSource
    /// The default the paper deviated from, and why (nil when the default was kept).
    public var defaultPaper: String
    public var deviationReason: String?
    /// The case's context revision, country and pinned pack at issue.
    public var caseContextRevision: Int?
    public var country: String?
    public var packID: String?
    public var packVersion: String?
    /// A later translation names the earlier output it translates (its receipt id); nil for an original.
    public var translationOf: UUID?
    /// The Mac's region at issue — recorded, never used to choose anything.
    public var macRegion: String?

    public var appLanguage: AppLanguage { AppLanguage(rawValue: language) ?? .en }
    public var reportPaper: CaseReportPaper { CaseReportPaper(rawValue: paper) ?? .a4 }
}

public nonisolated enum CaseIssuanceError: LocalizedError, Equatable, Sendable {
    case deviationNeedsReason(defaultPaper: String, chosen: String)
    case unknownTemplate(String)
    public var errorDescription: String? {
        switch self {
        case .deviationNeedsReason(let d, let c):
            return String(format: CaseContextText.text("issue.error.deviation", "The paper differs from this output's default (%1$@ → %2$@). Say why before issuing it."), d, c)
        case .unknownTemplate(let t):
            return String(format: CaseContextText.text("issue.error.template", "No output template “%@” exists in this build."), t)
        }
    }
}

/// The person's explicit choices in the output dialog (nil: take the default).
public nonisolated struct CaseIssuanceChoice: Sendable, Equatable {
    public var recipient: CaseOutputRecipient
    public var language: AppLanguage?
    public var paper: CaseReportPaper?
    public var deviationReason: String?
    public var translationOf: UUID?
    public init(recipient: CaseOutputRecipient, language: AppLanguage? = nil, paper: CaseReportPaper? = nil,
                deviationReason: String? = nil, translationOf: UUID? = nil) {
        self.recipient = recipient; self.language = language; self.paper = paper
        self.deviationReason = deviationReason; self.translationOf = translationOf
    }
}

/// An output template the app authors: a deliverable with its stable id, version and default paper (nil: the case's).
public nonisolated struct CaseDeliverable: Sendable, Equatable, Hashable {
    public let templateID: String
    public let version: String
    /// The deliverable's own paper, when it has one (none of the current ones do; the case decides).
    public let paper: CaseReportPaper?
    public init(templateID: String, version: String, paper: CaseReportPaper? = nil) {
        self.templateID = templateID; self.version = version; self.paper = paper
    }
    public static let caseFileReport = CaseDeliverable(templateID: "caseFileReport", version: "1")
    /// The case map export (export language, CS5 follow-up).
    public static let caseMap = CaseDeliverable(templateID: "caseMap", version: "1")
    /// The claim table (journalist's fact-check record).
    public static let claimTable = CaseDeliverable(templateID: "claimTable", version: "1")
}

public nonisolated enum CaseIssuanceDefaults {
    /// The paper of a country (ISO code); nil for "international"/"unspecified" or anything that is not a code.
    public static func paper(country: String?) -> CaseReportPaper? {
        guard let c = country, CaseCountry.isISOCode(c) else { return nil }
        return CaseReportPaper.forRegion(c)
    }

    /// The default paper and where it comes from: the deliverable's own → the case's country → the pinned pack's first
    /// country → A4 (the deliverable's default). The Mac's region is never consulted.
    public static func paper(deliverable: CaseDeliverable, context: CaseProfessionalContext?, pack: ProcedurePack?) -> (CaseReportPaper, CaseIssuanceSource) {
        if let p = deliverable.paper { return (p, .deliverable) }
        if let p = paper(country: context?.country) { return (p, .caseCountry) }
        if let p = paper(country: pack?.scope.countries.first) { return (p, .procedurePack) }
        return (.a4, .deliverable)
    }

    /// The default language: the export preference (Settings), else the interface language.
    public static func language(exportPreference: AppLanguage?, interface: AppLanguage) -> (AppLanguage, CaseIssuanceSource) {
        if let p = exportPreference { return (p, .exportPreference) }
        return (interface, .interface)
    }

    /// Resolve and freeze. A paper other than the default needs a reason; a language chosen in the dialog is recorded as
    /// chosen.
    public static func resolve(deliverable: CaseDeliverable, context: CaseProfessionalContext?, pack: ProcedurePack?,
                               interface: AppLanguage, exportPreference: AppLanguage?, choice: CaseIssuanceChoice,
                               macRegion: String? = Locale.current.region?.identifier) throws -> CaseIssuanceContext {
        let (defPaper, defPaperSource) = paper(deliverable: deliverable, context: context, pack: pack)
        let (defLang, defLangSource) = language(exportPreference: exportPreference, interface: interface)
        let paper = choice.paper ?? defPaper
        let reason = choice.deviationReason?.trimmingCharacters(in: .whitespacesAndNewlines)
        if paper != defPaper, (reason ?? "").isEmpty {
            throw CaseIssuanceError.deviationNeedsReason(defaultPaper: defPaper.rawValue, chosen: paper.rawValue)
        }
        let lang = choice.language ?? defLang
        return CaseIssuanceContext(templateID: deliverable.templateID, templateVersion: deliverable.version, recipient: choice.recipient,
                                   language: lang.rawValue, languageSource: choice.language == nil || choice.language == defLang ? defLangSource : .chosen,
                                   interfaceLanguage: interface.rawValue, paper: paper.rawValue,
                                   paperSource: paper == defPaper ? defPaperSource : .chosen, defaultPaper: defPaper.rawValue,
                                   deviationReason: paper == defPaper ? nil : reason,
                                   caseContextRevision: context?.revision, country: context?.country,
                                   packID: context?.packID, packVersion: context?.packVersion,
                                   translationOf: choice.translationOf, macRegion: macRegion)
    }
}

// MARK: - Authored text in the export language

/// The fixed words of an authored output (headings, labels), looked up in the EXPORT language. Quotations, names and
/// identifiers are never passed through here: they stay as written.
public nonisolated enum CaseIssuedText {
    /// Run `body` with every catalogue lookup in `language` (the authored text's language).
    public static func render<T>(in language: AppLanguage, _ body: () throws -> T) rethrows -> T {
        try L10n.withLanguage(language, body)
    }

    /// An original passage kept exactly as written, with its source reference; a translation, when one is supplied, is
    /// marked as a translation and printed with the original beside it.
    public static func quotation(original: String, sourceReference: String, originalLanguage: String?, translation: String? = nil) -> String {
        var out = "> “\(original)”\n> — \(sourceReference)"
        if let l = originalLanguage { out += " · " + String(format: CaseContextText.text("issue.quote.language", "original language: %@"), l) }
        out += "\n"
        if let t = translation {
            out += "\n_" + String(format: CaseContextText.text("issue.quote.translation", "Translation (not the original; the original passage is quoted above): %@"), t) + "_\n"
        }
        return out
    }

    /// The issuance block every authored output carries: recipient, language, template, paper (and why it deviates),
    /// the case's context revision and procedure, and, for a translation, the output it translates.
    public static func block(_ i: CaseIssuanceContext) -> String {
        var lines = ["## " + CaseContextText.text("issue.block.title", "Issue details")]
        let recipient = i.recipient.kind.label + (i.recipient.name.map { " — \($0)" } ?? "")
        lines.append("- " + CaseContextText.text("issue.block.recipient", "Recipient") + ": " + recipient)
        lines.append("- " + CaseContextText.text("issue.block.language", "Language") + ": " + i.appLanguage.nativeName)
        lines.append("- " + CaseContextText.text("issue.block.template", "Template") + ": \(i.templateID) · v\(i.templateVersion)")
        var paper = "- " + CaseContextText.text("issue.block.paper", "Paper") + ": " + (i.reportPaper == .a4 ? "A4" : "Letter")
        if let r = i.deviationReason { paper += " — " + String(format: CaseContextText.text("issue.block.deviation", "differs from the default (%1$@): %2$@"), i.defaultPaper == "a4" ? "A4" : "Letter", r) }
        lines.append(paper)
        if let rev = i.caseContextRevision { lines.append("- " + CaseContextText.text("issue.block.context", "Case context revision") + ": \(rev)") }
        if let p = i.packID { lines.append("- " + CaseContextText.text("issue.block.procedure", "Procedure") + ": \(p)" + (i.packVersion.map { " · \($0)" } ?? "")) }
        if let t = i.translationOf { lines.append("- " + CaseContextText.text("issue.block.translationOf", "Translation of the issued output") + ": \(t.uuidString)") }
        return lines.joined(separator: "\n") + "\n"
    }
}

// MARK: - Verification of issued bytes

/// The result of checking a file against the output it claims to be.
public nonisolated enum CaseIssuedVerification: Equatable, Sendable {
    /// The bytes are exactly the bytes issued; the context they were issued with.
    case matches(outputID: UUID, issuance: CaseIssuanceContext?)
    case differs(outputID: UUID, expected: String, found: String)
    case notIssued
}

// MARK: - Received reports

/// A report RECEIVED as evidence (an expert's, an auditor's, a police report): its text, its heading hierarchy and its
/// artifact bytes are kept as received. The app never re-renders it; an authored report is a separate output.
public nonisolated struct CaseReceivedReport: Sendable, Equatable {
    public let sourceVersionID: UUID
    /// SHA-256 of the artifact bytes as received.
    public let artifactSHA256: String
    /// The text as received (never translated or normalised).
    public let text: String
    /// The heading hierarchy as received: (level, heading).
    public let headings: [CaseReceivedHeading]

    public init(sourceVersionID: UUID, artifact: Data, text: String) {
        self.sourceVersionID = sourceVersionID
        self.artifactSHA256 = StudioRecordRepository.sha256(artifact)
        self.text = text
        self.headings = Self.headings(in: text)
    }

    /// Markdown-style and numbered headings ("1.", "1.2", "2.3.1 Findings") in order, with their level.
    public static func headings(in text: String) -> [CaseReceivedHeading] {
        var out: [CaseReceivedHeading] = []
        for raw in text.components(separatedBy: "\n") {
            let t = raw.trimmingCharacters(in: .whitespaces)
            guard !t.isEmpty else { continue }
            if t.hasPrefix("#") {
                let level = t.prefix { $0 == "#" }.count
                out.append(CaseReceivedHeading(level: level, text: t.dropFirst(level).trimmingCharacters(in: .whitespaces)))
                continue
            }
            // "2.3.1 Title": numbered heading, level = number of parts.
            let head = t.prefix { $0.isNumber || $0 == "." }
            if !head.isEmpty, head.first?.isNumber == true, t.count > head.count, t[t.index(t.startIndex, offsetBy: head.count)] == " " {
                let parts = head.split(separator: ".").filter { !$0.isEmpty }
                let rest = t.dropFirst(head.count).trimmingCharacters(in: .whitespaces)
                if !parts.isEmpty, parts.count <= 4, rest.first?.isUppercase == true || rest.first?.isLetter == true, rest.count < 120 {
                    out.append(CaseReceivedHeading(level: parts.count, text: rest))
                }
            }
        }
        return out
    }

    /// The received artifact is unchanged when its bytes still hash to what was recorded.
    public func isUnchanged(_ bytes: Data) -> Bool { StudioRecordRepository.sha256(bytes) == artifactSHA256 }
}

public nonisolated struct CaseReceivedHeading: Sendable, Equatable {
    public let level: Int
    public let text: String
}
