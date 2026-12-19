//
//  ResearchReporting.swift
//  Kalsmritikosh
//
//  Form standards §B7 (owner instructions 2026-12-12, Researcher / Historian):
//  • Archival work: a structured locator (collection, series, box, folder, item, creator, date, repository, digital locator,
//    access conditions) — each when relevant — so a second researcher can find the folio from the export; the verbatim
//    transcription and the editor's interventions are kept and printed apart.
//  • Systematic reviews only: the PRISMA 2020 checklist with where each item is reported. The item list is Table 1 of
//    Page MJ et al., "The PRISMA 2020 statement", BMJ 2021;372:n71 (read on PubMed Central, PMC8005924, 2026-12-13 — the
//    prisma-statement.org checklist page was reachable but links the checklist as PDF/Word only); CC BY 4.0. The item
//    topics stay in English, the checklist's own language. A completed flow diagram covers item 16a only: every other
//    applicable item without a location stays a gap. Historians' archival work carries no PRISMA obligation.
//

import Foundation

// MARK: - Archival locator

public nonisolated struct ArchivalLocator: Codable, Sendable, Equatable {
    public var collection: String?
    public var series: String?
    public var box: String?
    public var folder: String?
    public var item: String?
    public var creator: String?
    public var date: String?
    /// A URL, persistent identifier or catalogue reference online.
    public var digitalLocator: String?
    public var accessConditions: String?
    public init(collection: String? = nil, series: String? = nil, box: String? = nil, folder: String? = nil, item: String? = nil,
                creator: String? = nil, date: String? = nil, digitalLocator: String? = nil, accessConditions: String? = nil) {
        self.collection = collection; self.series = series; self.box = box; self.folder = folder; self.item = item
        self.creator = creator; self.date = date; self.digitalLocator = digitalLocator; self.accessConditions = accessConditions
    }
}

// The cases and the placement rule are shared (SyncCore/CaseDomain/CaseProfessionRules.swift); the words stay here.
public extension EditorialInterventionKind {
    var label: String {
        switch self {
        case .expansion: return CaseContextText.text("res.iv.expansion", "Abbreviation expanded")
        case .supplied: return CaseContextText.text("res.iv.supplied", "Text supplied")
        case .sic: return CaseContextText.text("res.iv.sic", "Error kept (sic)")
        case .omission: return CaseContextText.text("res.iv.omission", "Passage omitted")
        case .normalisation: return CaseContextText.text("res.iv.normalisation", "Spelling normalised")
        case .conjecture: return CaseContextText.text("res.iv.conjecture", "Conjectural reading")
        }
    }
}

/// One editorial intervention: the passage exactly as in the source and the editor's reading — never written into the
/// transcription itself.
public nonisolated struct EditorialIntervention: Codable, Sendable, Equatable, Identifiable {
    public var id = UUID()
    public let kind: EditorialInterventionKind
    public let asInSource: String
    public let reading: String
    public let note: String
}

nonisolated public extension ArchivalItem {
    /// The locator lines that are recorded (label, value), from the repository down to the folio.
    var locatorLines: [(String, String)] {
        let l = locator ?? ArchivalLocator()
        let pairs: [(String, String?)] = [
            (CaseContextText.text("slice.ui.res.repository", "Repository"), repository),
            (CaseContextText.text("res.loc.collection", "Collection"), l.collection),
            (CaseContextText.text("res.loc.series", "Series"), l.series),
            (CaseContextText.text("res.loc.box", "Box"), l.box),
            (CaseContextText.text("res.loc.folder", "Folder"), l.folder),
            (CaseContextText.text("res.loc.item", "Item"), l.item),
            (CaseContextText.text("slice.ui.res.shelfMark", "Shelf mark"), shelfMark),
            (CaseContextText.text("slice.ui.res.folio", "Folio"), folio),
            (CaseContextText.text("res.loc.creator", "Creator"), l.creator),
            (CaseContextText.text("res.loc.date", "Date"), l.date),
            (CaseContextText.text("res.loc.digital", "Digital locator"), l.digitalLocator),
            (CaseContextText.text("res.loc.access", "Access conditions"), l.accessConditions)
        ]
        return pairs.compactMap { label, v in
            guard let v, !v.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            return (label, v)
        }
    }

    /// Interventions whose passage is not in the transcription as read (the transcription is never altered to fit).
    var interventionProblems: [String] {
        (interventions ?? []).filter { !EditorialInterventionKind.fits($0.asInSource, transcription) }.map {
            String(format: CaseContextText.text("res.iv.notFound", "Intervention on “%@” does not match the transcription"), $0.asInSource)
        }
    }
}

// MARK: - PRISMA 2020

public nonisolated struct PRISMAItem: Sendable, Equatable {
    public let id: String
    public let section: String
    public let topic: String
}

public nonisolated enum PRISMA2020 {
    /// Where the item list was read.
    public static let source = "Page MJ et al. The PRISMA 2020 statement. BMJ 2021;372:n71, Table 1 (PMC8005924, read 2026-12-13); CC BY 4.0"
    /// Table 1 of the statement, in order (topics in the checklist's own language).
    public static let items: [PRISMAItem] = [
        .init(id: "1", section: "Title", topic: "Title"), .init(id: "2", section: "Abstract", topic: "Abstract"),
        .init(id: "3", section: "Introduction", topic: "Rationale"), .init(id: "4", section: "Introduction", topic: "Objectives"),
        .init(id: "5", section: "Methods", topic: "Eligibility criteria"), .init(id: "6", section: "Methods", topic: "Information sources"),
        .init(id: "7", section: "Methods", topic: "Search strategy"), .init(id: "8", section: "Methods", topic: "Selection process"),
        .init(id: "9", section: "Methods", topic: "Data collection process"), .init(id: "10a", section: "Methods", topic: "Data items — outcomes"),
        .init(id: "10b", section: "Methods", topic: "Data items — other variables"), .init(id: "11", section: "Methods", topic: "Study risk of bias assessment"),
        .init(id: "12", section: "Methods", topic: "Effect measures"), .init(id: "13a", section: "Methods", topic: "Synthesis methods — eligibility for each synthesis"),
        .init(id: "13b", section: "Methods", topic: "Synthesis methods — data preparation"), .init(id: "13c", section: "Methods", topic: "Synthesis methods — tabulation and display"),
        .init(id: "13d", section: "Methods", topic: "Synthesis methods — methods and rationale"), .init(id: "13e", section: "Methods", topic: "Synthesis methods — heterogeneity"),
        .init(id: "13f", section: "Methods", topic: "Synthesis methods — sensitivity analyses"), .init(id: "14", section: "Methods", topic: "Reporting bias assessment"),
        .init(id: "15", section: "Methods", topic: "Certainty assessment"), .init(id: "16a", section: "Results", topic: "Study selection — flow"),
        .init(id: "16b", section: "Results", topic: "Study selection — excluded studies that appear to meet the criteria"),
        .init(id: "17", section: "Results", topic: "Study characteristics"), .init(id: "18", section: "Results", topic: "Risk of bias in studies"),
        .init(id: "19", section: "Results", topic: "Results of individual studies"), .init(id: "20a", section: "Results", topic: "Results of syntheses — characteristics and risk of bias"),
        .init(id: "20b", section: "Results", topic: "Results of syntheses — statistical syntheses"), .init(id: "20c", section: "Results", topic: "Results of syntheses — heterogeneity"),
        .init(id: "20d", section: "Results", topic: "Results of syntheses — sensitivity analyses"), .init(id: "21", section: "Results", topic: "Reporting biases"),
        .init(id: "22", section: "Results", topic: "Certainty of evidence"), .init(id: "23a", section: "Discussion", topic: "Discussion — interpretation"),
        .init(id: "23b", section: "Discussion", topic: "Discussion — limitations of the evidence"), .init(id: "23c", section: "Discussion", topic: "Discussion — limitations of the review processes"),
        .init(id: "23d", section: "Discussion", topic: "Discussion — implications"), .init(id: "24a", section: "Other information", topic: "Registration"),
        .init(id: "24b", section: "Other information", topic: "Protocol"), .init(id: "24c", section: "Other information", topic: "Protocol amendments"),
        .init(id: "25", section: "Other information", topic: "Support"), .init(id: "26", section: "Other information", topic: "Competing interests"),
        .init(id: "27", section: "Other information", topic: "Availability of data, code and other materials")
    ]
}

/// Where one checklist item is reported (section, page, supplementary file), or why it does not apply.
public nonisolated struct PRISMAEntry: Codable, Sendable, Equatable, Hashable {
    public var location: String?
    public var notApplicable: String?
    public init(location: String? = nil, notApplicable: String? = nil) { self.location = location; self.notApplicable = notApplicable }
}

public extension ResearchReview {
    /// Where each item is reported: the recorded location, else (item 16a only) the flow derived from the recorded
    /// screening decisions.
    func prismaLocation(_ id: String) -> String? {
        if let l = prismaChecklist?[id]?.location, !l.trimmed.isEmpty { return l }
        if id == "16a", totalsDerived, flow.pending == 0 { return CaseContextText.text("res.prisma.flow", "Section 2 — flow derived from the screening decisions") }
        return nil
    }

    /// The applicable items not yet reported (an item marked not applicable needs its reason).
    var prismaGaps: [PRISMAItem] {
        PRISMA2020.items.filter { item in
            if let na = prismaChecklist?[item.id]?.notApplicable, !na.trimmed.isEmpty { return false }
            return prismaLocation(item.id) == nil
        }
    }

    func prismaChecklistMarkdown() -> String {
        var out = "## 5. " + CaseContextText.text("res.prisma.title", "PRISMA 2020 checklist") + "\n\n"
        out += "_" + CaseContextText.text("res.prisma.source", "Item list") + ": \(PRISMA2020.source). "
        out += CaseContextText.text("res.prisma.scope", "For systematic reviews; use the reporting guideline that fits the study type. Not reviewed by a practitioner.") + "_\n\n"
        out += "| # | " + CaseContextText.text("res.prisma.topic", "Topic") + " | " + CaseContextText.text("res.prisma.where", "Reported at") + " |\n|---|---|---|\n"
        for item in PRISMA2020.items {
            let where_: String
            if let na = prismaChecklist?[item.id]?.notApplicable, !na.trimmed.isEmpty {
                where_ = CaseContextText.text("res.prisma.na", "Not applicable") + " — " + na
            } else {
                where_ = prismaLocation(item.id) ?? CaseContextText.text("res.prisma.gap", "NOT REPORTED")
            }
            out += "| \(item.id) | \(item.section): \(item.topic) | \(where_) |\n"
        }
        let gaps = prismaGaps
        if !gaps.isEmpty {
            out += "\n**" + String(format: CaseContextText.text("res.prisma.gaps", "%lld applicable item(s) not yet reported"), gaps.count) + ":** "
            out += gaps.map { "\($0.id) \($0.topic)" }.joined(separator: "; ") + "\n\n"
        }
        return out
    }
}
