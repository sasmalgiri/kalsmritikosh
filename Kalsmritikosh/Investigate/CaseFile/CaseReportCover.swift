//
//  CaseReportCover.swift
//  Kalsmritikosh
//
//  Love programme L3 (owner 2026-12-06) — the case report's cover and how it was prepared, completed:
//  • the client (who commissioned the work) as the case records it — never guessed; "Client not recorded" otherwise;
//  • the report's version: the issued-output revision (CS5's issuance records) when it is issued, "draft" when not;
//  • Draft / Approved: Approved only when the case's report approval of exactly this revision exists;
//  • the AI involvement statement, read from the case's recorded AI run facts (never a model name).
//
//  The report's fixed words are looked up in the language the report is written in (`CaseReportText`): the export
//  language while an issued output is rendered (CS5's `L10n.withLanguage`), English otherwise. Quotations, names,
//  identifiers and document content are never passed through it.
//

import Foundation

/// The report's fixed words in the report's own language: the export language while an issued output is rendered
/// (`L10n.withLanguage`, CaseIssuance), English otherwise — a report not issued stays English whatever the interface.
public nonisolated enum CaseReportText {
    public static var bundle: Bundle {
        guard let lang = L10n.overrideLanguage, let b = L10n.languageBundle(lang) else { return L10n.englishBundle }
        return b
    }

    public static func text(_ key: String, _ english: String) -> String {
        guard !english.isEmpty else { return english }
        return bundle.localizedString(forKey: key, value: english, table: CaseContextText.table)
    }

    /// `text` with `String(format:)` arguments in the report's language.
    public static func format(_ key: String, _ english: String, _ args: CVarArg...) -> String {
        String(format: text(key, english), arguments: args)
    }

    /// The report's own language: the export language while issued, English otherwise. Words shared with the screen
    /// (labels and warnings that read the interface catalogue through `L10n.bundle`) are read in it with
    /// `L10n.withLanguage(CaseReportText.language)`.
    public static var language: AppLanguage { L10n.overrideLanguage ?? .en }

    /// One fixed text as every report language writes it (English first): to recognise it in a report issued in any
    /// language (the appendix heading that marks where the human text ends).
    public static func everyLanguage(_ key: String, _ english: String) -> [String] {
        var out = [english]
        for lang in AppLanguage.allCases where lang != .en {
            guard let b = L10n.languageBundle(lang) else { continue }
            let t = b.localizedString(forKey: key, value: english, table: CaseContextText.table)
            if !out.contains(t) { out.append(t) }
        }
        return out
    }
}

/// What the case records about AI use, read for the report (`CaseAIRecordRepository.reportUse`).
public nonisolated struct CaseReportAIUse: Sendable, Equatable {
    /// Finished AI runs (done or answered from the run cache).
    public var finishedRuns = 0
    /// The provider kinds those runs used ("included" = an AI plan through the relay, "anthropic" = the person's own key).
    public var providerKinds: Set<String> = []
    /// Case documents the AI read for the case picture.
    public var documentsRead = 0
    /// AI findings kept in the case (each passed the quote check).
    public var findingsKept = 0
    /// AI writes the check refused (their quoted words were not found in the cited document).
    public var writesRefused = 0

    public init() {}

    public var aiWasUsed: Bool { finishedRuns > 0 || documentsRead > 0 || findingsKept > 0 }
}

/// The cover facts that come from outside the case file: the issue (version, the named client recipient) and the approval
/// of this revision. Set by the output service around the render (`CaseOutputService.prepare` / `prepareReportDocument`).
public nonisolated struct CaseReportCover: Sendable, Equatable {
    /// The issued-output revision of the case report (1 for the first issue); nil: not issued (a draft preview).
    public var version: Int?
    /// The client named as the recipient in the issue dialog, when the recipient is a client.
    public var recipientClient: String?
    /// Who approved exactly this revision of the case, and when; nil: a draft.
    public var approvedBy: String?
    public var approvedAt: Date?

    public init(version: Int? = nil, recipientClient: String? = nil, approvedBy: String? = nil, approvedAt: Date? = nil) {
        self.version = version; self.recipientClient = recipientClient; self.approvedBy = approvedBy; self.approvedAt = approvedAt
    }

    @TaskLocal public static var current: CaseReportCover?
}

extension CaseFileDocuments {
    /// The client as the case records it: the client named as the recipient of this issue, else a case reference labelled
    /// "Client", else — where the profession's intake asks for the client (lawyer, genealogist) — the person recorded there.
    /// Nil: nothing recorded (the cover then says so; a client is never guessed).
    static func client(_ s: CaseFileSnapshot, persona: WorkPersona?, cover: CaseReportCover?) -> String? {
        if let named = cover?.recipientClient { return named }
        for r in s.profile.intake.references {
            let label = r.label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let value = r.value.trimmingCharacters(in: .whitespacesAndNewlines)
            if label == "client", !value.isEmpty { return value }
        }
        let intakeIsClient = persona == .lawyer || persona == .genealogist
        guard intakeIsClient, !s.profile.intake.anonymous else { return nil }
        let who = s.profile.intake.complainant?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return who.isEmpty ? nil : who
    }

    /// The cover's client, version and Draft / Approved lines.
    static func coverLines(_ s: CaseFileSnapshot, persona: WorkPersona?, cover: CaseReportCover?) -> String {
        var o = ""
        if let name = client(s, persona: persona, cover: cover) {
            o += CaseReportText.format("report.cover.client", "Client: %@", name) + "\n"
        } else {
            o += CaseReportText.text("report.cover.clientNotRecorded", "Client not recorded") + "\n"
        }
        if let v = cover?.version {
            o += CaseReportText.format("report.cover.version", "Version: %@", String(v)) + "\n"
        } else {
            o += CaseReportText.text("report.cover.versionDraft", "Version: draft (not issued)") + "\n"
        }
        if let by = cover?.approvedBy {
            let when = d(cover?.approvedAt)
            o += CaseReportText.format("report.cover.approved", "Status: **Approved** — approved by %1$@ on %2$@; the approval covers this revision of the case", by, when) + "\n"
        } else {
            o += CaseReportText.text("report.cover.draft", "Status: **Draft** — not approved") + "\n"
        }
        return o
    }

    /// The plan or provider kind an AI run used, in words (never a model name).
    static func aiProviderWords(_ kind: String) -> String {
        switch kind {
        case "included":
            return CaseReportText.text("report.ai.provider.plan", "an AI plan (AI Included, AI Pro or Highest Precision), through the publisher's relay")
        case "anthropic":
            return CaseReportText.text("report.ai.provider.ownKey", "the investigator's own Anthropic key")
        default:
            return CaseReportText.text("report.ai.provider.other", "another online AI provider")
        }
    }

    /// The AI involvement statement of "How this report was prepared".
    static func aiInvolvement(_ use: CaseReportAIUse?) -> String {
        guard let use else {
            return "- " + CaseReportText.text("report.ai.notRead", "AI involvement: not read when this report was written; check the case's AI record.") + "\n"
        }
        guard use.aiWasUsed else {
            return "- " + CaseReportText.text("report.ai.none", "AI involvement: none. No AI read the documents of this case; the report was prepared without AI, from the app's own reading of the documents and the investigator's entries.") + "\n"
        }
        let kinds = use.providerKinds.sorted().map(aiProviderWords)
        var under = kinds.joined(separator: CaseReportText.text("report.ai.provider.and", " and "))
        if kinds.isEmpty { under = CaseReportText.text("report.ai.provider.notRecorded", "a plan or provider not recorded with the run") }
        var o = "- " + CaseReportText.format("report.ai.used", "AI involvement: AI read the documents of this case, under %@.", under) + "\n"
        o += "  - " + CaseReportText.format("report.ai.counts", "Case documents the AI read: %1$@ · finished AI runs: %2$@", String(use.documentsRead), String(use.finishedRuns)) + "\n"
        o += "  - " + CaseReportText.format("report.ai.check", "What the evidence check verified: AI findings kept in the case: %1$@ — the quoted words of each were found in the case document it cites. AI writes refused because their quoted words were not found: %2$@.", String(use.findingsKept), String(use.writesRefused)) + "\n"
        o += "  - " + CaseReportText.text("report.ai.limit", "The check confirms the quoted words, not the AI's reading of them; the findings and dispositions in this report are the investigator's.") + "\n"
        return o
    }

    /// One Markdown table cell: on one line, an inner bar escaped ("\|") so the cell keeps it; the words unchanged.
    static func tableCell(_ s: String) -> String {
        let oneLine = s.replacingOccurrences(of: "\r\n", with: " ").replacingOccurrences(of: "\n", with: " ")
        return oneLine.replacingOccurrences(of: "|", with: "\\|")
    }
}
