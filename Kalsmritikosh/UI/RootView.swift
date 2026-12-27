//
//  RootView.swift
//  Kalsmritikosh
//
//  Modern macOS shell. Replaces the old 16-tab TabView with a
//  NavigationSplitView + grouped sidebar — the standard shape for a
//  content-dense Mac app. Sidebars and toolbars pick up Liquid Glass
//  automatically from the system; we add standard materials only for
//  the floating ingest-status pill (content-layer element).
//

import SwiftUI
#if canImport(TipKit)
import TipKit
#endif
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif
import UniformTypeIdentifiers

// MARK: - Navigation model

/// Every surface the app exposes, grouped into sidebar sections. One
/// source of truth for title + SF Symbol + section so the sidebar and
/// the detail switch never drift apart.
public enum Destination: String, CaseIterable, Identifiable, Hashable {
    case home
    case ask, search
    case work
    case workCenter
    case registers
    case workspaces
    case dataLab
    case timeline, history, findings, notebook, dossier, explore, matrix, compareDocs, connections, story
    case reasoning, hypotheses, hrStudio, privilegeStudio, siuStudio, faStudio, jnStudio
    case rsStudio, gnStudio, ccStudio, inStudio, dsStudio
    case sopBoard
    case fundFlow, emailThreads
    case review
    case handoff
    case transcripts
    case insights, changes
    case knowledge, assertions, answers, audit, verifyReceipt, library, saved
    case authenticity, citations, freshness, trends, query
    case sources, convert, completeness, live
    case redaction, caseload
    case cases
    /// Navigation merge (scope 2026-11-06 §3): the Evidence and Outputs areas and the More tools list.
    case evidence, outputs, moreTools
    case guide, settings, sutra

    public var id: String { rawValue }

    /// CS3: the screen's name in the interface language (`dest.<id>`, Shell table). Identity is the raw value, never the
    /// title; the palette also matches the English name.
    var title: String { title(L10n.bundle) }

    func title(_ b: Bundle) -> String {
        switch self {
        case .home:         return String(localized: "dest.home", defaultValue: "Home", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .ask:          return String(localized: "dest.ask", defaultValue: "Ask", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .search:       return String(localized: "dest.search", defaultValue: "Search", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .work:         return String(localized: "dest.work", defaultValue: "Professional Jobs", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .workCenter:   return String(localized: "dest.workCenter", defaultValue: "Work Center", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .registers:    return String(localized: "dest.registers", defaultValue: "Logs & Trackers", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .dataLab:      return String(localized: "dest.dataLab", defaultValue: "DataLab", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .handoff:      return String(localized: "dest.handoff", defaultValue: "Handoff & Review", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .workspaces:   return String(localized: "dest.workspaces", defaultValue: "Workspaces", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .timeline:     return String(localized: "dest.timeline", defaultValue: "Timeline", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .history:      return String(localized: "dest.history", defaultValue: "History", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .findings:     return String(localized: "dest.findings", defaultValue: "Findings", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .notebook:     return String(localized: "dest.notebook", defaultValue: "Notebook", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .dossier:      return String(localized: "dest.dossier", defaultValue: "Dossier", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .explore:      return String(localized: "dest.explore", defaultValue: "Explore", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .matrix:       return String(localized: "dest.matrix", defaultValue: "Cross-Doc Matrix", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .compareDocs:  return String(localized: "dest.compareDocs", defaultValue: "Compare Documents", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .connections:  return String(localized: "dest.connections", defaultValue: "Connections", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .fundFlow:     return String(localized: "dest.fundFlow", defaultValue: "Fund Flow", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .emailThreads: return String(localized: "dest.emailThreads", defaultValue: "Email Threads", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .story:        return String(localized: "dest.story", defaultValue: "Case Story", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .reasoning:    return String(localized: "dest.reasoning", defaultValue: "Reasoning Studio", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .hypotheses:   return String(localized: "dest.hypotheses", defaultValue: "Competing Hypotheses", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .hrStudio:     return String(localized: "dest.hrStudio", defaultValue: "HR Investigation", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .privilegeStudio: return String(localized: "dest.privilegeStudio", defaultValue: "Privilege Log", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .siuStudio:    return String(localized: "dest.siuStudio", defaultValue: "SIU Report", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .faStudio:     return String(localized: "dest.faStudio", defaultValue: "Expert Report", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .jnStudio:     return String(localized: "dest.jnStudio", defaultValue: "Fact-Check", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .rsStudio:     return String(localized: "dest.rsStudio", defaultValue: "Evidence Review", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .gnStudio:     return String(localized: "dest.gnStudio", defaultValue: "Proof Argument", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .ccStudio:     return String(localized: "dest.ccStudio", defaultValue: "Publish Package", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .inStudio:     return String(localized: "dest.inStudio", defaultValue: "Emergency Binder", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .dsStudio:     return String(localized: "dest.dsStudio", defaultValue: "Dispute File", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .sopBoard:     return String(localized: "dest.sopBoard", defaultValue: "Compliance Board", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .review:       return String(localized: "dest.review", defaultValue: "Review", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .transcripts:  return String(localized: "dest.transcripts", defaultValue: "Transcripts", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .insights:     return String(localized: "dest.insights", defaultValue: "Insights", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .changes:      return String(localized: "dest.changes", defaultValue: "What Changed", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .knowledge:    return String(localized: "dest.knowledge", defaultValue: "Knowledge", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .assertions:   return String(localized: "dest.assertions", defaultValue: "Assertions", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .answers:      return String(localized: "dest.answers", defaultValue: "Answers", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .audit:        return String(localized: "dest.audit", defaultValue: "Audit", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .verifyReceipt: return String(localized: "dest.verifyReceipt", defaultValue: "Verify Receipt", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .library:      return String(localized: "dest.library", defaultValue: "Subjects", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .saved:        return String(localized: "dest.saved", defaultValue: "Saved", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .authenticity: return String(localized: "dest.authenticity", defaultValue: "Authenticity", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .citations:    return String(localized: "dest.citations", defaultValue: "Citations", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .freshness:    return String(localized: "dest.freshness", defaultValue: "Freshness", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .trends:       return String(localized: "dest.trends", defaultValue: "Trends", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .query:        return String(localized: "dest.query", defaultValue: "Query", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .caseload:     return String(localized: "dest.caseload", defaultValue: "Caseload", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .cases:        return String(localized: "dest.cases", defaultValue: "Cases", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .evidence:     return String(localized: "dest.evidence", defaultValue: "Evidence", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .outputs:      return String(localized: "dest.outputs", defaultValue: "Outputs", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .moreTools:    return String(localized: "dest.moreTools", defaultValue: "Everything else", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .sources:      return String(localized: "dest.sources", defaultValue: "Sources", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .convert:      return String(localized: "dest.convert", defaultValue: "Convert", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .completeness: return String(localized: "dest.completeness", defaultValue: "Reading quality", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .live:         return String(localized: "dest.live", defaultValue: "Reading progress", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .redaction:    return String(localized: "dest.redaction", defaultValue: "Redaction", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .guide:        return String(localized: "dest.guide", defaultValue: "Guide", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .sutra:        return String(localized: "dest.sutra", defaultValue: "Constitution", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        case .settings:     return String(localized: "dest.settings", defaultValue: "Settings", table: "Shell", bundle: b, comment: "Name of a screen (sidebar, toolbar, ⌘K palette).")
        }
    }

    var icon: String {
        switch self {
        case .home:         return "house"
        case .ask:          return "bubble.left.and.text.bubble.right"
        case .search:       return "magnifyingglass"
        case .work:         return "person.crop.rectangle.stack"
        case .workCenter:   return "list.bullet.clipboard"
        case .registers:    return "tray.full"
        case .dataLab:      return "tablecells.badge.ellipsis"
        case .handoff:      return "checkmark.seal"
        case .workspaces:   return "folder.badge.gearshape"
        case .timeline:     return "calendar.day.timeline.left"
        case .history:      return "book.closed"
        case .findings:     return "checkmark.seal"
        case .notebook:     return "note.text"
        case .dossier:      return "person.text.rectangle"
        case .explore:      return "point.3.connected.trianglepath.dotted"
        case .matrix:       return "square.grid.3x3.topleft.filled"
        case .compareDocs:  return "square.split.2x1"
        case .connections:  return "point.topleft.down.to.point.bottomright.curvepath"
        case .fundFlow:     return "arrow.triangle.branch"
        case .emailThreads: return "envelope.badge.person.crop"
        case .story:        return "book.pages"
        case .reasoning:    return "brain.head.profile"
        case .hypotheses:   return "tablecells"
        case .hrStudio:     return "person.2.badge.gearshape"
        case .privilegeStudio: return "lock.doc"
        case .siuStudio:    return "shield.lefthalf.filled"
        case .faStudio:     return "dollarsign.arrow.circlepath"
        case .jnStudio:     return "newspaper"
        case .rsStudio:     return "doc.text.magnifyingglass"
        case .gnStudio:     return "person.text.rectangle"
        case .ccStudio:     return "shippingbox"
        case .inStudio:     return "book.closed"
        case .dsStudio:     return "doc.plaintext"
        case .sopBoard:     return "checklist.checked"
        case .review:       return "checkmark.bubble"
        case .transcripts:  return "waveform"
        case .insights:     return "lightbulb.max"
        case .changes:      return "bell.badge"
        case .knowledge:    return "books.vertical"
        case .assertions:   return "scroll"
        case .answers:      return "text.bubble"
        case .audit:        return "shield.lefthalf.filled"
        case .verifyReceipt: return "checkmark.seal"
        case .library:      return "books.vertical.fill"
        case .saved:        return "bookmark"
        case .authenticity: return "checkmark.shield"
        case .citations:    return "quote.bubble"
        case .freshness:    return "clock.badge.exclamationmark"
        case .trends:       return "chart.xyaxis.line"
        case .query:        return "line.3.horizontal.decrease.circle"
        case .caseload:     return "square.stack.3d.up"
        case .cases:        return "folder.badge.person.crop"
        case .evidence:     return "tray.and.arrow.down.fill"
        case .outputs:      return "tray.full"
        case .moreTools:    return "square.grid.2x2"
        case .sources:      return "folder"
        case .convert:      return "arrow.right.doc.on.clipboard"
        case .completeness: return "checklist"
        case .live:         return "waveform.path.ecg"
        case .redaction:    return "eye.slash"
        case .guide:        return "book"
        case .sutra:        return "building.columns"
        case .settings:     return "gearshape"
        }
    }

    /// ⌘1…⌘9 quick-jumps. Navigation merge (2026-11-07): ⌘1–⌘4 are the four areas (Cases, Evidence,
    /// Search, Outputs); ⌘5 asks a question (Search ▸ Ask), ⌘6 More tools, ⌘7 Timeline, ⌘8 Reading progress,
    /// ⌘9 Settings. Before: ⌘1 Ask, ⌘2 Search, ⌘3 Timeline, ⌘4 Insights, ⌘5 Knowledge, ⌘6 Sources,
    /// ⌘7 Convert, ⌘8 Live, ⌘9 Settings (Insights, Knowledge and Convert are in More tools and ⌘K).
    static let quickShortcuts: [(key: KeyEquivalent, dest: Destination)] = [
        ("1", .cases), ("2", .evidence), ("3", .search), ("4", .outputs),
        ("5", .ask), ("6", .moreTools), ("7", .timeline),
        ("8", .live), ("9", .settings)
    ]

    /// The shortcut card's wording for a quick-jump (the area a screen opens in, where it is not obvious).
    var shortcutLabel: String {
        switch self {
        case .ask: return "Ask a question (Search)"
        case .live: return "Reading progress (Evidence)"
        default: return title
        }
    }

    /// The visible "⌘N" hint for a hotbar screen, or nil if it has none.
    var shortcutHint: String? {
        Self.quickShortcuts.first { $0.dest == self }
            .map { "⌘\($0.key.character)" }
    }

    /// One-line explanation of what each screen is for. Shown in header
    /// tooltips and as the command-palette subtitle.
    var blurb: String {
        switch self {
        case .home:         return String(localized: "dest.blurb.home", defaultValue: "Start here — pick the lens that fits your work", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .ask:          return String(localized: "dest.blurb.ask", defaultValue: "Ask in plain language; answers cite their evidence", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .search:       return String(localized: "dest.blurb.search", defaultValue: "Instant full-text search across every passage", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .work:         return String(localized: "dest.blurb.work", defaultValue: "Pick a professional focus and run its jobs — Investigator, Researcher, Journalist, Individual, Lawyer", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .workCenter:   return String(localized: "dest.blurb.workCenter", defaultValue: "Run a guided workflow step by step — gated steps, per-field guidance, and a numbered document for every confirmed step", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .registers:    return String(localized: "dest.blurb.registers", defaultValue: "Your day-to-day logs — interviews & statements, records requests (FOIA), and a research log. Each entry is editable and keeps its full change history", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .dataLab:      return String(localized: "dest.blurb.dataLab", defaultValue: "Build cited datasets over your evidence — transform, test scenarios, check quality; every cell drills to its source", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .handoff:      return String(localized: "dest.blurb.handoff", defaultValue: "Review a matter's findings and evidence, then record the human decisions that hand it off — approve, close, reopen", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .workspaces:   return String(localized: "dest.blurb.workspaces", defaultValue: "Organize a matter, case, or project — a filtered view over your evidence", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .timeline:     return String(localized: "dest.blurb.timeline", defaultValue: "Chronological view of all dated events", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .history:      return String(localized: "dest.blurb.history", defaultValue: "Narrative reconstruction of what happened", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .findings:     return String(localized: "dest.blurb.findings", defaultValue: "Every fact by status — proven, inferred, contradicted, missing", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .notebook:     return String(localized: "dest.blurb.notebook", defaultValue: "Your saved notes and working pages", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .dossier:      return String(localized: "dest.blurb.dossier", defaultValue: "Everything known about a person or entity", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .explore:      return String(localized: "dest.blurb.explore", defaultValue: "Entity graph — see who and what connects", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .matrix:       return String(localized: "dest.blurb.matrix", defaultValue: "Ask one question across every document — what each source says, cited", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .compareDocs:  return String(localized: "dest.blurb.compareDocs", defaultValue: "Compare two or more documents field by field — agreements, disagreements, and what no source settles", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .connections:  return String(localized: "dest.blurb.connections", defaultValue: "Find the shortest chain of relationships linking two people or organizations", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .fundFlow:     return String(localized: "dest.blurb.fundFlow", defaultValue: "See how money moved between parties — payer to payee — drawn from your evidence", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .emailThreads: return String(localized: "dest.blurb.emailThreads", defaultValue: "A big email dump, deduplicated and grouped into conversations", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .story:        return String(localized: "dest.blurb.story", defaultValue: "The whole cited story of a subject — timeline, parties, clauses, roadblocks, gaps", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .reasoning:    return String(localized: "dest.blurb.reasoning", defaultValue: "Run a root-cause investigation start to finish — brainstorm, 5 Whys, a fishbone diagram, a conclusion, and an approval-ready report", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .hypotheses:   return String(localized: "dest.blurb.hypotheses", defaultValue: "Weigh competing explanations against your evidence — an Analysis of Competing Hypotheses matrix that ranks by fewest inconsistencies", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .hrStudio:     return String(localized: "dest.blurb.hrStudio", defaultValue: "Run a workplace investigation the real-life way — mandate, allegations, evidence, credibility, classified findings — and produce the exact report an investigator signs", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .privilegeStudio: return String(localized: "dest.blurb.privilegeStudio", defaultValue: "Build an FRCP 26(b)(5) privilege log — describe each withheld document enough to test the claim without revealing it, QC, and serve the exact table", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .siuStudio:    return String(localized: "dest.blurb.siuStudio", defaultValue: "Work a referred claim the SIU way — red flags against objective criteria, loss chronology, investigation, discrepancies, and the exact disposition report", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .faStudio:     return String(localized: "dest.blurb.faStudio", defaultValue: "Follow the money like a testifying expert — named tracing method, sourced schedule, findings distinct from opinion, and the FRCP 26(a)(2)(B) report", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .jnStudio:     return String(localized: "dest.blurb.jnStudio", defaultValue: "Prepare a contested story the newsroom way — claim-by-claim verification, a right-of-reply log with deadlines, and the pre-publication memo", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .rsStudio:     return String(localized: "dest.blurb.rsStudio", defaultValue: "Run a review the published way — PRISMA screening counts, one extraction row per included study, and a GRADE-rated synthesis", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .gnStudio:     return String(localized: "dest.blurb.gnStudio", defaultValue: "Answer a genealogical question to the Genealogical Proof Standard — research log with nil results, conflicts resolved, written proof argument", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .ccStudio:     return String(localized: "dest.blurb.ccStudio", defaultValue: "Ship a piece professionally — claims checked to sources, rights cleared, disclosures confirmed, corrections path in place", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .inStudio:     return String(localized: "dest.blurb.inStudio", defaultValue: "Build the family emergency binder — key people, where every document and account lives, your instructions, printable", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .dsStudio:     return String(localized: "dest.blurb.dsStudio", defaultValue: "Put a personal dispute on paper — insurance claim, deposit, employment or refund — with the timeline and the document behind each line, filled from your case", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .sopBoard:     return String(localized: "dest.blurb.sopBoard", defaultValue: "Every external SOP the app implements, at the edition verified, with periodic re-checks so compliance is maintained over time", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .review:       return String(localized: "dest.blurb.review", defaultValue: "Resolve contradictions and follow up on missing evidence", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .transcripts:  return String(localized: "dest.blurb.transcripts", defaultValue: "Timecoded transcripts — search, play, quote audio & video", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .insights:     return String(localized: "dest.blurb.insights", defaultValue: "Auto-surfaced gaps, contradictions and patterns", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .changes:      return String(localized: "dest.blurb.changes", defaultValue: "What's new or resolved since your last review — as documents arrive", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .knowledge:    return String(localized: "dest.blurb.knowledge", defaultValue: "People, organisations, events and distilled memory", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .assertions:   return String(localized: "dest.blurb.assertions", defaultValue: "Extracted claims with their supporting evidence", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .answers:      return String(localized: "dest.blurb.answers", defaultValue: "Past answers with their evidence — replayable and auditable", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .audit:        return String(localized: "dest.blurb.audit", defaultValue: "Chain-of-custody and every human decision — the append-only record", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .verifyReceipt: return String(localized: "dest.blurb.verifyReceipt", defaultValue: "Open an exported receipt and re-check its hash chain — genuine or tampered", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .library:      return String(localized: "dest.blurb.library", defaultValue: "What recurs across your documents — choose one to read its story", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .saved:        return String(localized: "dest.blurb.saved", defaultValue: "Your bookmarked questions", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .authenticity: return String(localized: "dest.blurb.authenticity", defaultValue: "Check a file's provenance — fingerprint, capture metadata, editing traces, PDF edit markers", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .citations:    return String(localized: "dest.blurb.citations", defaultValue: "Build layered Evidence Explained citations — full note, short note, bibliography", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .freshness:    return String(localized: "dest.blurb.freshness", defaultValue: "Confirmed facts ranked by how long since they were checked — catch stale ones before they're reused", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .trends:       return String(localized: "dest.blurb.trends", defaultValue: "Patterns across everything — activity over time, event types, entity makeup", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .query:        return String(localized: "dest.blurb.query", defaultValue: "Ask a precise question of your library — pick a subject, add filters, run. No SQL to write; see the SQL if you want", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .caseload:     return String(localized: "dest.blurb.caseload", defaultValue: "Every matter triaged by how much attention it needs", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .cases:        return String(localized: "dest.blurb.cases", defaultValue: "Every investigation from intake to closure: triage, plan, tasks, people, evidence and findings", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .evidence:     return String(localized: "dest.blurb.evidence", defaultValue: "Add and review documents — sources, library, processing and what could be read — for the open case or the whole library", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .outputs:      return String(localized: "dest.blurb.outputs", defaultValue: "Saved answers, saved questions, notes, work products and exports", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .moreTools:    return String(localized: "dest.blurb.moreTools", defaultValue: "Every specialist screen — case analysis views, professional workspaces, records and checks, archive analysis", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .sources:      return String(localized: "dest.blurb.sources", defaultValue: "Folders being watched and read", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .convert:      return String(localized: "dest.blurb.convert", defaultValue: "Turn files between formats, back and forth", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .completeness: return String(localized: "dest.blurb.completeness", defaultValue: "How well each document was read, and which could not be read", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .live:         return String(localized: "dest.blurb.live", defaultValue: "What was read, what is still being read and what could not be read; the engine's technical details one click away", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .redaction:    return String(localized: "dest.blurb.redaction", defaultValue: "Remove text from a PDF for real — flattened and verified, not just a black box", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .guide:        return String(localized: "dest.blurb.guide", defaultValue: "What every screen does, and how facts are graded", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .sutra:        return String(localized: "dest.blurb.sutra", defaultValue: "The constitution the app runs on — every phase, the tooling it earns, its obligations, human decisions, and prohibited conclusions", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        case .settings:     return String(localized: "dest.blurb.settings", defaultValue: "Modes, privacy, models and diagnostics", table: "Shell", bundle: L10n.bundle, comment: "What a screen is for (palette subtitle and tooltip).")
        }
    }

    /// Sidebar / More tools groups (navigation merge 2026-11-07). The first four are the global areas;
    /// the rest are what More tools lists. Every destination is in exactly one group.
    enum Group: String, CaseIterable, Identifiable {
        case cases        = "Cases"
        case evidence     = "Evidence"
        case search       = "Search"
        case outputs      = "Outputs"
        case caseViews    = "Case analysis views"
        case professional = "Professional workspaces"
        case records      = "Records and checks"
        case archive      = "Archive and analysis"
        case system       = "Settings and help"

        var id: String { rawValue }

        /// CS3: the group's name in the interface language (the raw value is its stable identity).
        var title: String {
            switch self {
            case .cases: return String(localized: "group.cases", defaultValue: "Cases", table: "Shell", bundle: L10n.bundle, comment: "Name of a group of screens (sidebar, Everything else).")
            case .evidence: return String(localized: "group.evidence", defaultValue: "Evidence", table: "Shell", bundle: L10n.bundle, comment: "Name of a group of screens (sidebar, Everything else).")
            case .search: return String(localized: "group.search", defaultValue: "Search", table: "Shell", bundle: L10n.bundle, comment: "Name of a group of screens (sidebar, Everything else).")
            case .outputs: return String(localized: "group.outputs", defaultValue: "Outputs", table: "Shell", bundle: L10n.bundle, comment: "Name of a group of screens (sidebar, Everything else).")
            case .caseViews: return String(localized: "group.caseViews", defaultValue: "Case analysis views", table: "Shell", bundle: L10n.bundle, comment: "Name of a group of screens (sidebar, Everything else).")
            case .professional: return String(localized: "group.professional", defaultValue: "Professional workspaces", table: "Shell", bundle: L10n.bundle, comment: "Name of a group of screens (sidebar, Everything else).")
            case .records: return String(localized: "group.records", defaultValue: "Records and checks", table: "Shell", bundle: L10n.bundle, comment: "Name of a group of screens (sidebar, Everything else).")
            case .archive: return String(localized: "group.archive", defaultValue: "Archive and analysis", table: "Shell", bundle: L10n.bundle, comment: "Name of a group of screens (sidebar, Everything else).")
            case .system: return String(localized: "group.system", defaultValue: "Settings and help", table: "Shell", bundle: L10n.bundle, comment: "Name of a group of screens (sidebar, Everything else).")
            }
        }

        /// Every member, whatever is switched on.
        var allItems: [Destination] {
            switch self {
            case .cases:        return [.cases, .home, .workspaces, .caseload]
            case .evidence:     return [.evidence, .sources, .library, .completeness, .live]
            case .search:       return [.search, .ask]
            case .outputs:      return [.outputs, .answers, .saved, .notebook, .handoff]
            case .caseViews:    return [.timeline, .history, .story, .dossier, .explore, .connections, .findings, .assertions,
                                        .hypotheses, .review, .insights, .changes, .matrix, .compareDocs, .fundFlow, .emailThreads, .transcripts]
            case .professional: return [.work, .workCenter, .registers, .dataLab, .reasoning, .hrStudio, .privilegeStudio, .siuStudio,
                                        .faStudio, .jnStudio, .rsStudio, .gnStudio, .ccStudio, .inStudio, .dsStudio]
            case .records:      return [.audit, .verifyReceipt, .authenticity, .citations, .redaction, .convert]
            case .archive:      return [.knowledge, .trends, .freshness, .query]
            case .system:       return [.settings, .guide, .moreTools, .sutra, .sopBoard]
            }
        }

        /// What is listed: a retired pack's screen only with its pack on (A5 — the creator's Publish
        /// Package studio). Its route still resolves either way (PaletteCatalog.entries, SurfaceOpener).
        var items: [Destination] {
            allItems.filter { $0.requiredPack.map(ProductModuleFlags.isEnabled) ?? true }
        }

        /// Whether More tools lists this group (the four areas are in the sidebar instead).
        var inMoreTools: Bool { ![.cases, .evidence, .search, .outputs].contains(self) }

        /// The destination the simplified sidebar shows for this group: an area's own row, More tools for
        /// the specialist groups, Settings for the utilities.
        var simplePrimary: Destination {
            switch self {
            case .cases:    return .cases
            case .evidence: return .evidence
            case .search:   return .search
            case .outputs:  return .outputs
            case .caseViews, .professional, .records, .archive: return .moreTools
            case .system:   return .settings
            }
        }

        /// Short uppercase caption shown under each header group.
        var shortTitle: String {
            switch self {
            case .cases:        return String(localized: "group.short.cases", defaultValue: "CASES", table: "Shell", bundle: L10n.bundle, comment: "Short upper-case caption of a group of screens in the sidebar.")
            case .evidence:     return String(localized: "group.short.evidence", defaultValue: "EVIDENCE", table: "Shell", bundle: L10n.bundle, comment: "Short upper-case caption of a group of screens in the sidebar.")
            case .search:       return String(localized: "group.short.search", defaultValue: "SEARCH", table: "Shell", bundle: L10n.bundle, comment: "Short upper-case caption of a group of screens in the sidebar.")
            case .outputs:      return String(localized: "group.short.outputs", defaultValue: "OUTPUTS", table: "Shell", bundle: L10n.bundle, comment: "Short upper-case caption of a group of screens in the sidebar.")
            case .caseViews:    return String(localized: "group.short.caseViews", defaultValue: "VIEWS", table: "Shell", bundle: L10n.bundle, comment: "Short upper-case caption of a group of screens in the sidebar.")
            case .professional: return String(localized: "group.short.professional", defaultValue: "WORK", table: "Shell", bundle: L10n.bundle, comment: "Short upper-case caption of a group of screens in the sidebar.")
            case .records:      return String(localized: "group.short.records", defaultValue: "RECORDS", table: "Shell", bundle: L10n.bundle, comment: "Short upper-case caption of a group of screens in the sidebar.")
            case .archive:      return String(localized: "group.short.archive", defaultValue: "ARCHIVE", table: "Shell", bundle: L10n.bundle, comment: "Short upper-case caption of a group of screens in the sidebar.")
            case .system:       return String(localized: "group.short.system", defaultValue: "SYSTEM", table: "Shell", bundle: L10n.bundle, comment: "Short upper-case caption of a group of screens in the sidebar.")
            }
        }

        /// One-line explanation of what the group is for (header tooltip, More tools).
        var blurb: String {
            switch self {
            case .cases:        return String(localized: "group.blurb.cases", defaultValue: "Start and resume a case; projects that group several cases", table: "Shell", bundle: L10n.bundle, comment: "What a group of screens is for (More tools, tooltip).")
            case .evidence:     return String(localized: "group.blurb.evidence", defaultValue: "Add and review documents for the open case or the whole library", table: "Shell", bundle: L10n.bundle, comment: "What a group of screens is for (More tools, tooltip).")
            case .search:       return String(localized: "group.blurb.search", defaultValue: "Search or ask — in the open case first, the whole library when you choose it", table: "Shell", bundle: L10n.bundle, comment: "What a group of screens is for (More tools, tooltip).")
            case .outputs:      return String(localized: "group.blurb.outputs", defaultValue: "Saved answers, notes, work products and exports", table: "Shell", bundle: L10n.bundle, comment: "What a group of screens is for (More tools, tooltip).")
            case .caseViews:    return String(localized: "group.blurb.caseViews", defaultValue: "Timelines, people, connections, findings and comparisons. These read the whole library; a case file has its own chronology, people and evidence.", table: "Shell", bundle: L10n.bundle, comment: "What a group of screens is for (More tools, tooltip).")
            case .professional: return String(localized: "group.blurb.professional", defaultValue: "Professional jobs, guided workflows, registers and the profession studios", table: "Shell", bundle: L10n.bundle, comment: "What a group of screens is for (More tools, tooltip).")
            case .records:      return String(localized: "group.blurb.records", defaultValue: "Custody and audit records, receipts, provenance checks, citations, redaction and file conversion", table: "Shell", bundle: L10n.bundle, comment: "What a group of screens is for (More tools, tooltip).")
            case .archive:      return String(localized: "group.blurb.archive", defaultValue: "The structured knowledge base, trends, stale facts and precise queries over the whole archive", table: "Shell", bundle: L10n.bundle, comment: "What a group of screens is for (More tools, tooltip).")
            case .system:       return String(localized: "group.blurb.system", defaultValue: "Settings, help and the procedures the app follows", table: "Shell", bundle: L10n.bundle, comment: "What a group of screens is for (More tools, tooltip).")
            }
        }
    }
}

// MARK: - Root

public struct RootView: View {
    @Environment(AppState.self) private var appState
    @AppStorage("kalsmritikosh.onboarding.shown") private var onboardingShown: Bool = false
    @State private var presentingOnboarding = false
    @State private var selection: Destination? = RootView.launchDestination(restored: nil)
    /// iPhone: the split view collapses to one column — the sidebar until a screen is chosen, then that screen (with
    /// the system's back button to the sidebar). Ignored where both columns show (iPad, the Mac).
    @State private var compactColumn: NavigationSplitViewColumn = .sidebar
    /// Game-style quick-swap: the previously-viewed screen, so ⌘\ toggles
    /// straight back to it (like weapon quick-swap in shooters).
    @State private var previousSelection: Destination = .cases
    /// HYBRID MODE (owner request 2026-09-16) — the app runs ONE unified mode
    /// with NO user toggle. The presentation is the calm primary navigation
    /// (Stage 7: a new user completes the flagship workflows without learning a
    /// taxonomy); every specialist surface stays reachable through the header
    /// search + ⌘K palette, so nothing is lost — only decluttered.
    private let simpleMode = true
    /// ENGINE POWER — hybrid: the full stack is always on (embeddings, vector
    /// search, on-device AI) with the AEE's adaptive escalation providing the
    /// fast path when full reasoning isn't needed. No user Full/Lightning
    /// toggle. Same FeatureFlags.fullPowerMode key, forced true at launch.
    @AppStorage("kalsmritikosh.feature.fullPower") private var fullPower: Bool = true
    /// Semantic-index backlog (embedded chunks vs total), refreshed every 30s
    /// — drives the caption under the Engine picker so Lightning's deferred
    /// indexing is never silent.
    @State private var semanticBacklog: (done: Int, total: Int) = (0, 0)
    /// Presents the native "Add files" importer (SwiftUI-managed, sizes correctly).
    @State private var showAddFiles = false
    /// Presents the add-folder importer (from the ⌘K palette).
    @State private var showAddFolder = false
    @State private var showWorkflowTemplates = false
    /// ⌘K command palette visibility.
    @State private var showPalette: Bool = false
    @State private var showImportQueue = false   // W1-9
    @State private var openTool: ToolHub?         // plan tools menu (grouped)
    /// D-10 — set when a palette/menu entry targets a Settings group; the
    /// router hands it to SettingsView, which expands + scrolls + flashes.
    @State private var pendingSettingsAnchor: SettingsAnchor?
    /// "?" keyboard cheat-sheet visibility.
    @State private var showShortcutHelp: Bool = false
    /// Text in the always-visible header search box.
    @State private var headerSearch: String = ""
    /// Focus handle for the header search field — must be RESIGNED when the
    /// ⌘K palette opens, or the field keeps first responder and swallows the
    /// palette's keystrokes (1.0.1 bug: palette worked only once per launch).
    @FocusState private var headerSearchFocused: Bool
    /// Chosen persona (GuidePersona.id). Empty = not yet picked → first-run
    /// picker. Drives the "For you" sidebar section (persona's own screens).
    @AppStorage("kalsmritikosh.persona") private var personaID: String = ""
    /// GUI walk 2026-12-08: the window's title and the sidebar's words follow the chosen profession at once ("Matters" for
    /// a lawyer); read through ShellWords.current() alone, the title kept "Cases" until something else redrew the window.
    @AppStorage(WorkProfile.personaKey, store: AppDefaults.store) private var workPersonaRaw: String = ""
    private var shellWords: ShellWords { _ = workPersonaRaw; return .current() }

    /// The user's most recently visited screens (raw values, newest first).
    /// Drives the "For you" sidebar rows: the last 4 features actually used —
    /// blank until there is real history, never a canned list.
    @AppStorage("kalsmritikosh.recentDestinations") private var recentDestinationsBlob: String = ""
    /// First-run / "change focus" persona picker sheet.
    @State private var showPersonaPicker = false
    /// Which sidebar groups are expanded (Advanced mode only). Default = ALL expanded so the
    /// navigation is visible on first open; the user can collapse a group by clicking its header.
    /// (Simple mode ignores this — it shows one flat row per group, no collapsing.)
    @State private var expandedGroups: Set<Destination.Group> = Set(Destination.Group.allCases)
    /// Sidebar column visibility. Pinned to `.all` so the sidebar is ALWAYS shown by default —
    /// otherwise a narrow window lets NavigationSplitView auto-collapse it and the navigation
    /// "disappears". The user can still hide it via the toolbar toggle.
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @Namespace private var sidebarNS

    /// SHELL-001 live wiring — browser-style Back/Forward across surfaces.
    /// The durable model + repository landed with SHELL-001; this connects
    /// them to the actual UI: every navigate() pushes an entry, the toolbar
    /// chevrons walk the cursor, and the whole history autosaves so a
    /// relaunch resumes exactly where the user left off.
    @State private var navHistory = AppNavigationHistory()
    /// True once resume has run (or found nothing) — pushes before that
    /// would race the restored history.
    @State private var navRestored = false

    /// Single navigation entry point. Records the outgoing screen for the
    /// ⌘\ quick-swap, pushes the new location into the durable Back/Forward
    /// history (SHELL-001), then animates to the new one.
    private func navigate(to dest: Destination) {
        if let current = selection, current != dest { previousSelection = current }
        recordRecent(dest)
        withAnimation(Theme.springFast) { selection = dest }
        compactColumn = .detail   // iPhone: show the chosen screen (no effect where both columns show)
        navHistory.navigate(to: AppNavigationEntry(
            destination: Self.navBucket(for: dest),
            contextKind: "surface",
            contextID: dest.rawValue))
        autosaveNavHistory()
    }

    /// Back one location (⌘[ or the toolbar chevron).
    private func navGoBack() {
        guard let entry = navHistory.goBack() else { return }
        applyNavEntry(entry)
        autosaveNavHistory()
    }

    /// Forward one location (⌘] or the toolbar chevron).
    private func navGoForward() {
        guard let entry = navHistory.goForward() else { return }
        applyNavEntry(entry)
        autosaveNavHistory()
    }

    /// Show a history entry WITHOUT pushing (cursor moves only — that's the
    /// browser contract). The exact surface round-trips via contextID.
    private func applyNavEntry(_ entry: AppNavigationEntry) {
        guard let dest = entry.contextID.flatMap(Destination.init(rawValue:)) else { return }
        if let current = selection, current != dest { previousSelection = current }
        withAnimation(Theme.springFast) { selection = dest }
    }

    private func autosaveNavHistory() {
        let snapshot = navHistory
        Task { try? await appState.shellSession?.saveHistory(scopeKey: "shell.root", history: snapshot, at: Date()) }
    }

    /// Resume the last session's history (entries + cursor) and land on the
    /// exact surface that was open. Runs once, before any user navigation.
    private func resumeNavHistory() async {
        defer { navRestored = true }
        guard !navRestored else { return }
        if let history = try? await appState.shellSession?.loadHistory(scopeKey: "shell.root"),
           !history.isEmpty {
            navHistory = history
            if let entry = history.current { applyNavEntry(entry) }
        } else {
            // Fresh profile (no saved session): Home, which leads with "Start an investigation" and
            // "Resume a case" (I9; App Store completion §5). A returning person resumes above.
            let dest = Self.launchDestination(restored: nil)
            selection = dest
            navHistory.navigate(to: AppNavigationEntry(
                destination: Self.navBucket(for: dest),
                contextKind: "surface",
                contextID: dest.rawValue))
        }
    }

    /// The first screen: the restored session's surface for a returning person, Home for a fresh
    /// profile. Pure, so the rule is testable without a window.
    nonisolated static func launchDestination(restored: Destination?) -> Destination { restored ?? .home }

    /// Coarse mapping of every UI surface into the closed SHELL-001
    /// destination vocabulary; the EXACT surface rides in contextID.
    private static func navBucket(for dest: Destination) -> AppNavigationDestination {
        switch dest {
        case .home:                                                   return .home
        case .ask, .search, .answers, .saved:                         return .answers
        case .work, .workCenter, .registers:                          return .jobs
        case .sources, .convert, .live, .completeness, .workspaces,
             .redaction, .caseload:                                   return .sources
        case .cases:                                                  return .jobs
        case .timeline, .history, .changes:                           return .timeline
        case .knowledge, .assertions, .insights, .library,
             .transcripts, .authenticity, .citations,
             .freshness, .trends, .emailThreads, .query:              return .entities
        case .dataLab:                                                return .dataLab
        case .connections, .explore, .matrix, .compareDocs, .fundFlow: return .relationships
        case .findings, .notebook, .dossier, .story, .review,
             .handoff, .verifyReceipt, .audit, .reasoning, .hypotheses,
             .hrStudio, .privilegeStudio, .siuStudio, .faStudio,
             .jnStudio, .rsStudio, .gnStudio, .ccStudio, .inStudio, .dsStudio: return .reports
        case .guide, .settings, .sutra, .sopBoard:                    return .settings
        case .evidence:                                               return .sources
        case .outputs:                                                return .reports
        case .moreTools:                                              return .home
        }
    }

    public init() {}

    public var body: some View {
        // The root is flexible (GeometryReader) so the window never takes the split view's ideal height
        // (UI runs h/i: 5 038 and 3 685 pt windows with the subscription card, banner and tutorial off-screen).
        GeometryReader { root in
            phaseContent
                .frame(width: root.size.width, height: root.size.height)
        }
            // P0.5 — v1 is single-mode (.ledgerEventDriven pinned), so there is
            // NO user-visible mode chooser in release. The chooser is retained
            // only for internal/debug builds; release never wires the sheet.
            #if DEBUG
            .sheet(isPresented: Binding(
                get: { appState.showModeChooser },
                set: { appState.showModeChooser = $0 }
            )) {
                ModeChooserView(mustChoose: !FeatureFlags.shared.systemModeChosen)
                    .environment(appState)
            }
            #endif
    }

    @ViewBuilder
    private var phaseContent: some View {
        switch appState.phase {
        case .starting:
            loadingView
        case .failed(let message):
            failedView(message)
        case .needsRecoveryKey(let message):
            RecoveryKeyView(message: message)
        case .ready:
            // Pinned to the window (GeometryReader at the root): when anything is stacked around the split
            // view — the sample banner above it, the subscription screen over it — the window took the
            // split view's IDEAL height (3 685 pt on Professional Jobs, 5 038 pt on Home) and the banner,
            // strip, tutorial panel and subscription card landed below the display (UI runs h and i; the
            // macOS 26 split-view sizing already noted for the Ask surface). A flexible root has no ideal
            // height, so the window keeps its own size and the split view fills it.
            GeometryReader { geo in
                // UI run k: both widths are given explicitly. Left to itself the split view kept its own
                // minimum width beside the tutorial column, so the row overflowed the window — the sidebar
                // was pushed off the left edge and Next / Stop off the right.
                let tutorial = SampleArchiveMode.isActive && HelpTutorial.progress.isRunning
                let panel = tutorial ? min(320, max(240, (geo.size.width * 0.28).rounded())) : 0
                // iPhone: no room for a column — the tutorial sits below the app (40 % of the height) instead.
                let stacked = tutorial && Self.isPhoneWidth(geo.size.width)
                let mainWidth = stacked ? geo.size.width : max(0, geo.size.width - (tutorial ? panel + 1 : 0))
                let mainHeight = stacked ? (geo.size.height * 0.6).rounded() : geo.size.height
                (stacked ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))) {
                    bannerAndMain
                    .frame(width: mainWidth, height: mainHeight)
                    .clipped()
                    // §6.2 — the replayable tutorial is a column beside the sample case (UI run j: as an
                    // overlay it covered the Ask composer's Send button). It exists only in the sample
                    // mode, so replaying it cannot touch the person's own archive.
                    if tutorial {
                        Divider()
                        TutorialPanel(width: stacked ? geo.size.width : panel)
                            .frame(height: stacked ? max(0, geo.size.height - mainHeight - 1) : nil)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                // The split view keeps a minimum width of its own (about 1 040 pt), so the column needs
                // room beside it: the window grows by the column's width while the tutorial runs (within
                // the screen) and gives it back when it stops.
                .onChange(of: tutorial) { _, running in TutorialWindowRoom.adjust(running: running, by: 321) }
            }
        }
    }

    // MARK: Phase views

    private var loadingView: some View {
        VStack(spacing: 16) {
            Image(systemName: "sparkles")
                .scaledFont(40, weight: .light)
                .foregroundStyle(.tint)
                .symbolEffect(.pulse)
            ProgressView()
                .controlSize(.small)
            Text(appState.bootNote ?? "Starting Investigations Made Easy…")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .platformFrame(minWidth: 820, minHeight: 520)
    }

    private func failedView(_ message: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle.fill")
                .scaledFont(42)
                .foregroundStyle(.orange)
            Text("Investigations Made Easy couldn't start.")
                .font(.title2.weight(.semibold))
            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            // Deep dive 2026-11-14 batch 1 — the launch runs again (the failed boot closed its ledger).
            Button("Try again") { Task { await appState.retryStartup() } }
                .buttonStyle(.borderedProminent)
        }
        .padding(40)
        .platformFrame(minWidth: 820, minHeight: 520)
    }

    /// §1.1 — the sample ledger announces itself on every screen.
    @ViewBuilder
    private var bannerAndMain: some View {
        #if os(macOS)
        VStack(spacing: 0) {
            if SampleArchiveMode.isActive { SampleArchiveBanner() }
            main
        }
        #else
        // iPhone/iPad: the banner is inside each column (SampleBannerInColumn), never stacked above the split view —
        // stacked, the collapsed split view's push re-adjusted its insets without end and Search, Evidence, Cases and
        // Outputs froze; an inset on the whole split view was drawn over the navigation bar or the screens (2026-12-27).
        main
        #endif
    }

    /// Whether a width is a phone's (compact): never on the Mac.
    static func isPhoneWidth(_ width: CGFloat) -> Bool {
        #if os(macOS)
        false
        #else
        width < 600
        #endif
    }

    // MARK: Main split

    private var main: some View {
        NavigationSplitView(columnVisibility: $columnVisibility, preferredCompactColumn: $compactColumn) {
            // UI review 2026-12-18 (M5): the wordmark at the sidebar's top was drawn under the title bar (clipped) — the
            // sidebar starts where AppKit's content layout starts, like the detail stack.
            sidebar
                .modifier(BelowWindowToolbar())
                // iPhone only: there the sidebar is a screen of its own; on iPad it sits beside the detail column,
                // which carries them (in the 244 pt sidebar they took most of its height, 2026-12-27).
                .modifier(SampleBannerInColumn(enabled: PlatformDevice.isPhone))
                .modifier(PurchaseStripInColumn(enabled: PlatformDevice.isPhone))
        } detail: {
            // FLOATING-SIDEBAR FIX — below ~1040pt the split view FLOATS the
            // sidebar as an overlay whose invisible scrim swallows clicks on the
            // header buttons ("upper buttons not clickable when not full screen").
            // Watch the detail width and HIDE the docked sidebar instead of
            // letting it float; it reopens automatically when the window widens.
            // GUI walk 2026-12-08: every detail screen pinned to the viewport, not only the ones pinned one by one — an
            // unpinned Outputs reported its narrow-probe height, the window held 1,909 pt on a 956 pt screen and Outputs'
            // header and tabs were drawn under the toolbar.
            ViewportPinned { detailStack }
                #if os(macOS)
                // The Mac's floating-sidebar fix (above). On iPhone and iPad the split view collapses and shows its own
                // columns; flipping the visibility on every width change while a screen slid in re-laid the whole view
                // out without end (2026-12-27).
                .onGeometryChange(for: CGFloat.self) { proxy in proxy.size.width } action: { width in
                    if width < 760, columnVisibility != .detailOnly {
                        columnVisibility = .detailOnly
                    } else if width >= 900, columnVisibility == .detailOnly {
                        columnVisibility = .all
                    }
                }
                #endif
                .background(Theme.background)   // app theme (owner 2026-12-20): the window is the theme's cream
                .modifier(SampleBannerInColumn())
                .modifier(PurchaseStripInColumn())
        }
        .navigationSplitViewStyle(.balanced)
        .tint(Theme.brand)
        .platformFrame(minWidth: 1040, minHeight: 640)
        .background(WindowFrameClamp())   // UI journey 2026-10-30, D1: a launch frame taller than the screen is fitted to it
        .background(shortcutButtons)
        .overlay(paletteOverlay)
        .overlay(shortcutHelpOverlay)
        .onChange(of: showPalette) { _, open in
            // The header search field must give up first responder BEFORE the
            // palette claims it, or every keystroke keeps landing in the
            // header (palette-focus bug: worked only once per fresh launch).
            if open { headerSearchFocused = false }
        }
        .task { await resumeNavHistory() }   // SHELL-001 — resume last session's location + history
        .onReceive(NotificationCenter.default.publisher(for: .kalsmritikoshNavigate)) { note in
            if let raw = note.object as? String, let dest = Destination(rawValue: raw) {
                navigate(to: dest)
            }
        }
        // §6.6 — Help links land on the Guide (the Guide itself scrolls to the topic).
        .onReceive(NotificationCenter.default.publisher(for: .kalsmritikoshOpenHelp)) { _ in
            navigate(to: .guide)
        }
        // §6.1 — the introduction can be shown again from Help; it resets nothing.
        .onReceive(NotificationCenter.default.publisher(for: .kalsmritikoshReplayOnboarding)) { _ in
            presentingOnboarding = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .kalsmritikoshPaletteEntry)) { note in
            // Menu-bar items post catalog entry ids so menus and the palette
            // share ONE behavior table (D-10) — no second routing to drift.
            if let id = note.object as? String,
               let entry = PaletteCatalog.entries().first(where: { $0.id == id }) {
                handlePaletteTarget(entry.target)
            }
        }
        .onChange(of: appState.pendingWorkCenterDefID) { _, newValue in
            if newValue != nil { navigate(to: .workCenter) }
        }
        // CS2 — a kalsmritikosh://case/<id> link: its context was resolved from the ledger; Cases opens the case.
        .onChange(of: appState.deepLinkCaseID) { _, newValue in
            if newValue != nil { navigate(to: .cases) }
        }
        .task {
            // HYBRID MODE — the engine is always full power (no Lightning toggle).
            // Force it on at launch so a value persisted by an older build can't
            // strand the app in the retired Lightning path.
            if !fullPower { fullPower = true }
        }
        .task {
            // ENGINE POWER — refresh the semantic-index backlog caption.
            while !Task.isCancelled {
                let p = await appState.ingestProgress()
                semanticBacklog = (p.embedDone, p.embedTotal)
                try? await Task.sleep(nanoseconds: 30_000_000_000)
            }
        }
        .sheet(isPresented: $presentingOnboarding) {
            OnboardingView()
                .environment(appState)
        }
        // Owner 2026-12-06: one persona chooser and one subject chooser (WorkProfile) replace the five-way focus pick; the
        // focus setting the sidebar reads is written by the choice.
        .sheet(isPresented: $showPersonaPicker) {
            WorkProfileSheet { showPersonaPicker = false }
        }
        .task {
            if !onboardingShown && appState.bookmarks.roots.isEmpty && !SampleArchiveMode.isActive {
                presentingOnboarding = true
                onboardingShown = true
            }
            // First-run focus pick: if no persona chosen yet, prompt once.
            if personaID.isEmpty && !presentingOnboarding {
                showPersonaPicker = true
            }
        }
    }

    private var detailStack: some View {
        NavigationStack { detailStackContent }
    }

    /// The header search above every screen; on iPhone it steps aside while the keyboard is up for another field (with
    /// it, Ask's box had 4 pt left above the keyboard, 2026-12-27).
    private var showsAppHeader: Bool {
        #if os(macOS)
        true
        #else
        !(PlatformDevice.isPhone && PlatformKeyboard.shared.isVisible && !headerSearchFocused)
        #endif
    }

    private var detailStackContent: some View {
                VStack(spacing: 0) {
                    // O-3/O-7 — the Online bar (AI setup prompt, Online badge, failure banner) above every screen, as the
                    // first row of the detail's own stack. GUI walk 2026-12-09: as a safe-area inset (on the window, then
                    // on the detail column) the split view's column and this NavigationStack took only the toolbar's safe
                    // area from AppKit, so every header was drawn over or under the bar. In the stack, it pushes them down.
                    OnlineStatusBar().environment(appState)
                    if showsAppHeader {
                        appHeader
                        Divider()
                    }
                    detail
                }
                // GUI walk 2026-12-09 (1), measured on screen: this stack's top sat at the WINDOW's top, under the
                // toolbar (the Online bar's button at 6 pt, the header search field cut by the toolbar). It starts
                // where AppKit's content layout rect starts.
                .modifier(BelowWindowToolbar())
                .navigationTitle(selection?.personaTitle(shellWords) ?? "Investigations Made Easy")
                #if !os(macOS)
                // iPhone/iPad: the screen's name in the bar, small — every screen shows its own title below, and the large
                // title's collapsing area shifted the screens under it (Outputs' first rows lost their taps, 2026-12-27).
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    // SHELL-001 — browser-style location Back/Forward, deliberately
                    // distinct from any workflow's Prev/Next stepping.
                    ToolbarItemGroup(placement: .navigation) {
                        Button { navigate(to: .home) } label: { Label("Home", systemImage: "house").labelStyle(.iconOnly) }
                        .keyboardShortcut(.home, modifiers: .command)
                        .help("Home — back to the start screen")
                        Button(action: navGoBack) {
                            Image(systemName: "chevron.backward")
                        }
                        .accessibilityLabel("Back")
                        .disabled(!navHistory.canGoBack)
                        .keyboardShortcut("[", modifiers: .command)
                        .help("Back — previous place you visited  (⌘[)")
                        Button(action: navGoForward) {
                            Image(systemName: "chevron.forward")
                        }
                        .accessibilityLabel("Forward")
                        .disabled(!navHistory.canGoForward)
                        .keyboardShortcut("]", modifiers: .command)
                        .help("Forward  (⌘])")
                    }
                    ToolbarItem(placement: .primaryAction) {
                        // Release gaps 2026-12-18: the command palette, not a second search (its own symbol and name).
                        Button { showPalette = true } label: { Label("Go to", systemImage: "command").labelStyle(.iconOnly) }
                        .help("Go to any screen or run a command  (⌘K)")
                    }
                }
    }

    /// Engine picker binding. If background work is in flight, a change is held
    /// as `pendingEnginePower` and the confirmation dialog decides what happens;
    /// otherwise it flips immediately. The getter always returns the committed
    /// `fullPower`, so the segmented control stays put until the user confirms.
    private var sidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 3) {
                brandHeader
                    .padding(.bottom, 4)
                modeBadge
                    .padding(.bottom, 6)
                paletteButton
                    .padding(.bottom, 6)
                    // The add-folder importer (⌘K palette) lives on ITS OWN view:
                    // two .fileImporter modifiers on one view collide on macOS —
                    // only one presents, which silently killed "Add files".
                    .fileImporter(isPresented: $showAddFolder,
                                  allowedContentTypes: [.folder],
                                  allowsMultipleSelection: false) { result in
                        if case .success(let urls) = result, let url = urls.first {
                            let scoped = url.startAccessingSecurityScopedResource()
                            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                            try? appState.bookmarks.register(url: url)
                            navigate(to: .sources)
                            // UI journey run d (D-4): read the chosen folder now.
                            if appState.ingestRunState == .idle { Task { @MainActor in _ = await appState.ingestAllRoots() } }
                        }
                    }
                    // Case workflow (owner 2026-12-10): ⌘K ▸ Manage templates.
                    .sheet(isPresented: $showWorkflowTemplates) {
                        WorkflowTemplatesView { showWorkflowTemplates = false }.environment(appState)
                    }
                // ADD FILES — always-visible ingestion entry point: pick supported
                // files and the app reads them into your archive (folders are added
                // from Sources). Complements the auto-watched folders.
                Button {
                    showAddFiles = true
                } label: {
                    Label("Add files", systemImage: "plus.rectangle.on.folder")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .padding(.horizontal, 8)
                .padding(.bottom, 6)
                .help("Add files to your private archive so you can ask and cite over them. Supported: \(SourceType.attachableSummary)")
                .fileImporter(isPresented: $showAddFiles,
                              allowedContentTypes: SourceType.attachableContentTypes,
                              allowsMultipleSelection: true) { result in
                    if case .success(let urls) = result {
                        Task { await appState.ingestFiles(urls) }
                    }
                }
                // Plan tools — one menu listing only the tools whose module is on.
                if !ToolHub.available.isEmpty {
                    Menu {
                        ForEach(ToolHub.available) { hub in
                            Button { openTool = hub } label: { Label(hub.title, systemImage: hub.symbol) }
                        }
                    } label: {
                        Label("Tools", systemImage: "wrench.and.screwdriver").frame(maxWidth: .infinity)
                    }
                    .menuStyle(.borderlessButton)
                    .controlSize(.small)
                    .padding(.horizontal, 8)
                    .padding(.bottom, 6)
                    .sheet(item: $openTool) { ToolHubView(hub: $0).modifier(ConsentSheets(nested: true)) }
                }
                // W1-9 — the queue for added files.
                if ProductModuleFlags.isEnabled(.importQueue), !appState.importQueue.items.isEmpty {
                    Button {
                        showImportQueue = true
                    } label: {
                        Label("Import queue (\(appState.importQueue.pendingCount))", systemImage: "list.bullet.rectangle")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                    .padding(.horizontal, 8)
                    .padding(.bottom, 6)
                    .sheet(isPresented: $showImportQueue) { ImportQueueView(queue: appState.importQueue).modifier(ConsentSheets(nested: true)) }
                }
                // HYBRID MODE — the Simple/Advanced and Full power/Lightning
                // toggles were removed (owner request 2026-09-16): the app runs
                // one unified mode — full navigation + full-power adaptive engine.
                // D-6 — the honest deterministic-mode note (CLEAN_MACHINE step 6):
                // when no on-device generation is available, say WHY — the
                // FoundationModels unavailability hint — right where the engine
                // is chosen. The .ok + no-provider combination exists only in
                // the Release deterministic branch, so dev builds are unchanged.
                if let advice = appState.modelChoiceAdvice,
                   advice.severity == .ok, advice.currentProviderID == nil,
                   let hint = advice.details.first {
                    Label(hint, systemImage: "info.circle")
                        .font(.caption2).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 8)
                        .padding(.bottom, 6)
                }
                // ENGINE POWER visibility — the one honest caveat of the flip:
                // content ingested during Lightning has no semantic index yet.
                // Surface the backlog so catch-up is never silent.
                if semanticBacklog.total > 0 && semanticBacklog.done < semanticBacklog.total {
                    Label(
                        fullPower
                            ? "Semantic index catching up — \(semanticBacklog.done) of \(semanticBacklog.total)"
                            : "Semantic indexing paused — \(semanticBacklog.total - semanticBacklog.done) waiting",
                        systemImage: fullPower ? "arrow.triangle.2.circlepath" : "pause.circle"
                    )
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 6)
                    .help(fullPower
                          ? "New content becomes semantically searchable as the background index catches up. Exact and structured search already covers everything."
                          : "Lightning skips semantic indexing. Everything stays searchable by structure and full text; the semantic index resumes when you switch to Full power.")
                }
                // STOP ALL — always reachable while any background task is in flight
                // (bulk ingest, relationship extraction, semantic indexing, the idle
                // maintenance scan). Halts them at the next safe checkpoint; finished
                // work is kept and a later run resumes the rest. Hidden when idle so
                // the sidebar stays calm.
                if appState.hasStoppableBackgroundWork {
                    Button(role: .destructive) {
                        appState.stopAllBackgroundWork()
                    } label: {
                        Label("Stop all background work", systemImage: "stop.circle.fill")
                            .font(.caption2.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.red)
                    .controlSize(.small)
                    .padding(.horizontal, 8)
                    .padding(.bottom, 6)
                    .help("Stop reading documents, finding relationships and indexing now. Finished work is kept; a later run resumes the rest.")
                }
                onboardingTip
                personaSection
                if simpleMode {
                    // Navigation merge (scope 2026-11-06 §3): the four areas — Cases, Evidence, Search,
                    // Outputs — then More tools, Settings and Help. Every other screen opens from its
                    // area, from More tools or from the ⌘K palette, so nothing is lost. A row stays
                    // highlighted for every screen of its area (Library highlights Evidence).
                    Text("GO TO")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .tracking(0.5)
                        .padding(.horizontal, 12)
                        .padding(.top, 12)
                        .padding(.bottom, 2)
                    ForEach(Destination.primaries) { dest in
                        // Persona walk 2026-12-07: a lawyer's list is "Matters", a genealogist's "Research cases".
                        SidebarRow(dest: dest, isSelected: areaSelected(dest),
                                   namespace: sidebarNS,
                                   labelOverride: dest == .cases ? shellWords.casesTitle : nil) {
                            navigate(to: dest)
                        }
                    }
                    Divider().padding(.horizontal, 12).padding(.vertical, 4)
                    ForEach(Destination.utilities) { dest in
                        SidebarRow(dest: dest, isSelected: areaSelected(dest),
                                   namespace: sidebarNS,
                                   labelOverride: dest == .guide ? "Help" : nil) {
                            navigate(to: dest)
                        }
                    }
                } else {
                    // Advanced mode: every screen, grouped and collapsible (groups start expanded).
                    ForEach(Destination.Group.allCases) { group in
                        if !group.items.isEmpty {
                            collapsibleGroup(group, visible: group.items)
                        }
                    }
                }
            }
            .padding(8)
            .animation(Theme.springFast, value: selection)
        }
        .scrollContentBackground(.hidden)
        .background(
            LinearGradient(
                colors: [Theme.brand.opacity(0.07), Color.clear],
                startPoint: .top, endPoint: .bottom
            )
            .background(Theme.background)   // app theme (owner 2026-12-20): the sidebar is the theme's cream
            .ignoresSafeArea()
        )
        .navigationSplitViewColumnWidth(min: 220, ideal: 244, max: 320)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                maintenanceAskPrompt
                scanContinuePrompt
                // Persistent live-activity window pinned to the sidebar corner
                // (always visible — replaces the old auto-hiding pills). Tap to
                // open the full Live dashboard.
                LiveActivityPanel(onOpen: { navigate(to: .live) })
            }
            .animation(Theme.springSoft, value: appState.scanContinuePromptPending)
            .animation(Theme.springSoft, value: appState.maintenanceAskPending)
            .animation(Theme.springSoft, value: appState.maintenanceActive)
            .animation(Theme.springSoft, value: appState.ingestActiveCount)
            .animation(Theme.springSoft, value: appState.isDistillingMemory)
        }
    }

    /// The persona the user picked (nil until they choose one).
    private var currentPersona: GuidePersona? {
        GuideContent.personas.first { $0.id == personaID }
    }

    /// "For you" — the user's own last-used screens (up to 4, newest first),
    /// blank until there is real history. The focus (persona) is shown once,
    /// as the change control on the right — not duplicated in the label.
    @ViewBuilder
    private var personaSection: some View {
        if let p = currentPersona {
            // Persona walk 2026-12-07: "YOUR WORK · LAWYER OR LI…" was cut off by Change. The caption and Change
            // share the first line; the profession, in the chooser's words, has its own line and may wrap.
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text("YOUR WORK")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .tracking(0.5)
                    Spacer(minLength: 0)
                    Button("Change") { showPersonaPicker = true }
                        .font(.caption2)
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.brand)
                        .help("Click to change your work (Settings ▸ Your work)")
                }
                // Persona titles are phrased "For Lawyers" — strip the prefix and the plural when none is chosen.
                Text(WorkProfile.persona(AppDefaults.store)?.title ?? Self.personaRole(p.title))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 2)
            ForEach(recentDestinations) { dest in
                // Persona walk follow-up 2026-12-08: "Guided steps" for someone sorting out their own dispute (the same screen).
                SidebarRow(dest: dest, isSelected: selection == dest, namespace: sidebarNS,
                           labelOverride: dest == .work ? shellWords.jobsTitle : nil) {
                    navigate(to: dest)
                }
            }
        } else {
            Button {
                showPersonaPicker = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles").imageScale(.small).foregroundStyle(Theme.brand)
                    Text("Choose your focus").font(.caption.weight(.semibold))
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(Theme.brand.opacity(0.10), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 8)
            .padding(.top, 8)
            ForEach(recentDestinations) { dest in
                // Persona walk follow-up 2026-12-08: "Guided steps" for someone sorting out their own dispute (the same screen).
                SidebarRow(dest: dest, isSelected: selection == dest, namespace: sidebarNS,
                           labelOverride: dest == .work ? shellWords.jobsTitle : nil) {
                    navigate(to: dest)
                }
            }
        }
    }

    /// "For Lawyers" → "Lawyer", "For Everyone" → "Everyone".
    private static func personaRole(_ title: String) -> String {
        var t = title
        if t.hasPrefix("For ") { t = String(t.dropFirst(4)) }
        if t.hasSuffix("s") { t = String(t.dropLast()) }
        return t
    }

    /// An area row is highlighted for every screen of its area, unless that screen has its own
    /// persona shortcut row (one highlighted row at a time — the selection pill is shared).
    private func areaSelected(_ dest: Destination) -> Bool {
        let current = selection ?? .home
        return current.home == dest.home && !recentDestinations.contains(current)
    }

    /// The permanent sidebar destinations always shown under GO TO — the four areas, More tools,
    /// Settings and Help. The persona shortcuts are deduplicated against this set so nothing appears
    /// twice. (Before the merge: Home · Ask · Projects · Files · Outputs, then Settings.)
    private var permanentSidebarDestinations: Set<Destination> {
        Set(Destination.primaries + Destination.utilities)
    }

    /// The last 4 screens the user actually visited, newest first, EXCLUDING
    /// any already pinned under GO TO (Home + the group primaries + work
    /// surfaces) — so a recent never duplicates a permanent row. Empty until
    /// there is real, non-duplicate history.
    /// The shortcuts under the persona header are a FIXED set — the work most people come back to. A
    /// recently-visited list changed its rows on every screen change and pushed the permanent rows below
    /// it up and down (user evaluation 2026-11-02, M5; again in the agent UI run on f766b035).
    private var recentDestinations: [Destination] {
        NavigationCompat.personaShortcuts(permanent: permanentSidebarDestinations)
    }

    /// Record a visit: newest first, deduplicated, capped.
    private func recordRecent(_ dest: Destination) {
        guard dest != .home else { return }
        var raws = recentDestinationsBlob.split(separator: ",").map(String.init)
        raws.removeAll { $0 == dest.rawValue }
        raws.insert(dest.rawValue, at: 0)
        recentDestinationsBlob = raws.prefix(8).joined(separator: ",")
    }

    /// A collapsible sidebar group. Header click toggles it; collapsed by
    /// default so the sidebar isn't a wall of buttons. The chevron shows state.
    @ViewBuilder
    private func collapsibleGroup(_ group: Destination.Group, visible: [Destination]) -> some View {
        let expanded = expandedGroups.contains(group)
        Button {
            withAnimation(Theme.springFast) {
                if expanded { expandedGroups.remove(group) } else { expandedGroups.insert(group) }
            }
        } label: {
            HStack(spacing: 6) {
                Text(group.title.uppercased(with: L10n.locale))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .tracking(0.5)
                Spacer(minLength: 0)
                Image(systemName: expanded ? "chevron.down" : "chevron.right")
                    .scaledFont(9, weight: .semibold)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        if expanded {
            ForEach(visible) { dest in
                SidebarRow(dest: dest, isSelected: selection == dest, namespace: sidebarNS) {
                    navigate(to: dest)
                }
            }
        }
    }

    /// "Ask first" consent prompt. Appears when the Mac is idle and the
    /// user has chosen Ask mode. Run now / Not now resume the scheduler.
    @ViewBuilder
    private var maintenanceAskPrompt: some View {
        if appState.maintenanceAskPending {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "moon.zzz.fill")
                        .foregroundStyle(Theme.brand)
                        .imageScale(.small)
                    Text("Run maintenance now?")
                        .font(.caption.weight(.semibold))
                }
                Text("Your Mac is idle. Tidy summaries + memories in the background?")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button("Not now") { appState.respondToMaintenancePrompt(false) }
                        .controlSize(.small)
                        .buttonStyle(.pressable)
                    Button("Run now") { appState.respondToMaintenancePrompt(true) }
                        .controlSize(.small)
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.brand)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Theme.brand.opacity(0.35), lineWidth: 1)
            )
            .padding(.horizontal, 10)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    /// Owner decision 2026-08-15 — the idle background scan may START after
    /// 90 quiet seconds, but the moment the user RESUMES activity mid-pass
    /// this card asks whether to keep scanning or stop. Stop cancels the pass
    /// at its next rule boundary; the prior derived layers stay intact.
    @ViewBuilder
    private var scanContinuePrompt: some View {
        if appState.scanContinuePromptPending {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "wand.and.rays")
                        .foregroundStyle(Theme.brand)
                        .imageScale(.small)
                    Text("Background work running")
                        .font(.caption.weight(.semibold))
                }
                Text("You're back — reading your documents is still running. Keep going or stop?")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button("Stop") { appState.respondToScanContinuePrompt(continueScanning: false) }
                        .controlSize(.small)
                        .buttonStyle(.pressable)
                        .help("Pauses document reading (resume any time from Evidence ▸ Reading progress) and cancels the maintenance scan — nothing is left half-written.")
                    Button("Continue") { appState.respondToScanContinuePrompt(continueScanning: true) }
                        .controlSize(.small)
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.brand)
                        .help("Lets the work finish — you won't be asked again until it completes.")
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Theme.brand.opacity(0.35), lineWidth: 1)
            )
            .padding(.horizontal, 10)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    /// Gradient app wordmark at the top of the sidebar.
    private var brandHeader: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles")
                .scaledFont(15, weight: .bold)
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(Theme.brandGradient(), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .shadow(color: Theme.brand.opacity(0.35), radius: 5, y: 2)
            Text("Investigations Made Easy")
                .font(Theme.display(17, .bold))
                .foregroundStyle(Theme.brandGradient())
        }
        .padding(.horizontal, 8)
        .padding(.top, 6)
    }

    /// Always-visible badge showing the active system mode. Tapping opens
    /// the chooser (a change applies on next launch once booted). Also
    /// surfaces the count of files discovered this launch.
    /// New-files hint. The MODE chooser was removed (owner 2026-09-16, "zero
    /// mode choices"): the system runs one pinned engine, so there is nothing
    /// to choose. This is now a NON-interactive indicator shown only when new
    /// files arrived this session; when there are none it renders nothing, so
    /// the sidebar stays calm.
    @ViewBuilder
    private var modeBadge: some View {
        if appState.newFilesSinceLaunch > 0 {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .imageScale(.small)
                    .foregroundStyle(Theme.brandAlt)
                Text("\(appState.newFilesSinceLaunch) new files added")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Theme.brandAlt.opacity(0.10), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .padding(.horizontal, 8)
        }
    }

    /// First-run walkthrough tip (TipKit) — one ordered tip at a time,
    /// shown inline at the top of the sidebar. No-op once all are dismissed.
    @ViewBuilder
    private var onboardingTip: some View {
        #if canImport(TipKit)
        // The test host draws this window off-screen: the tips' store is the person's own, so it is left alone there.
        if #available(macOS 15.0, *), !TestHost.isActive, let tip = Onboarding.group.currentTip {
            TipView(tip)
                .tipBackground(.regularMaterial)
                .padding(.horizontal, 8)
                .padding(.bottom, 4)
        }
        #endif
    }

    // MARK: Header (grouped icon nav + always-on search)

    /// App header shown above every screen: an always-visible search box —
    /// type and press return to search the archive from anywhere, no
    /// navigation first. Navigation itself lives in the sidebar only; the
    /// per-screen icon strip was switched off (owner decision, 2026-08-23).
    private var appHeader: some View {
        VStack(spacing: 8) {
            headerSearchBar
                .padding(.horizontal, 16)
        }
        .padding(.vertical, 10)
        .background(.regularMaterial)
    }

    /// One group of the header: its icons in a row, a short caption below.
    private func headerGroup(_ group: Destination.Group) -> some View {
        VStack(spacing: 3) {
            HStack(spacing: 4) {
                ForEach(simpleMode ? group.items.filter { $0 == group.simplePrimary } : group.items) { dest in
                    headerIcon(dest)
                }
            }
            Text(group.shortTitle)
                .scaledFont(8, weight: .bold)
                .tracking(0.5)
                .foregroundStyle(.tertiary)
                .help(group.blurb)
        }
    }

    /// A single header icon button. Filled/brand when active; tooltip gives
    /// the screen's name, one-line explanation, and its ⌘N shortcut.
    private func headerIcon(_ dest: Destination) -> some View {
        let isSelected = selection == dest
        return Button {
            navigate(to: dest)
        } label: {
            Image(systemName: dest.icon)
                .scaledFont(13, weight: isSelected ? .bold : .regular)
                .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(Theme.brand))
                .frame(width: 30, height: 26)
                .background(
                    isSelected
                        ? AnyShapeStyle(Theme.brandGradient())
                        : AnyShapeStyle(Theme.brand.opacity(0.10)),
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )
                // Make the whole 30×26 frame the hover/hit region so the tooltip
                // fires anywhere over the chip, not just the glyph pixels.
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("\(dest.title) — \(dest.blurb)\(dest.shortcutHint.map { "  (\($0))" } ?? "")")
        .accessibilityLabel(dest.title)
        .accessibilityHint(dest.blurb)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Always-visible archive search. Enter seeds SearchView and jumps to it.
    private var headerSearchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search — the open case, or the whole library — type and press return…", text: $headerSearch)
                .textFieldStyle(.plain)
                .focused($headerSearchFocused)
                .onSubmit(runHeaderSearch)
            if !headerSearch.isEmpty {
                Button { headerSearch = "" } label: { Label("Clear", systemImage: "xmark.circle.fill").labelStyle(.iconOnly).foregroundStyle(.secondary) }
                .buttonStyle(.borderless)
            }
            // Release gaps 2026-12-18: the "⌘K" chip made this content search look like the command palette; the
            // palette is the toolbar's button and ⌘K.
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color.primary.opacity(0.05), in: Capsule())
        .overlay(Capsule().stroke(Theme.brand.opacity(0.15), lineWidth: 1))
    }

    private func runHeaderSearch() {
        let q = headerSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        // Gap review E01 (keyboard route): the query carries the case open when it was typed.
        appState.pendingSearchHandoff = SearchHandoff(caseID: ActiveCaseContext.caseID(), query: q, mode: .find)
        navigate(to: .search)
    }

    // MARK: Command palette + keyboard shortcuts

    /// Visible ⌘K affordance (best practice: pair a visible trigger with the
    /// hidden shortcut so the feature is discoverable).
    /// Release gaps 2026-12-18: the sidebar's "Jump to… ⌘K" field was a third search entry beside the toolbar's search
    /// field and its magnifier. The palette stays on ⌘K and the toolbar button; this zero-height view only anchors the
    /// sidebar's folder importer (two importers on one view collide on macOS).
    private var paletteButton: some View {
        Color.clear.frame(height: 0).accessibilityHidden(true)
    }

    /// Zero-size, invisible buttons that carry the app's window-scoped
    /// keyboard shortcuts: ⌘K palette, ⌘1…⌘9 hotbar (game-style quick
    /// slots), and ⌘\ quick-swap to the previous screen.
    private var shortcutButtons: some View {
        Group {
            Button("") { showPalette.toggle() }
                .keyboardShortcut("k", modifiers: .command)
            Button("") { navigate(to: previousSelection) }
                .keyboardShortcut("\\", modifiers: .command)
            // "?" opens the shortcut cheat-sheet — the discoverability
            // pattern the mature review platforms train users on.
            Button("") { showShortcutHelp.toggle() }
                .keyboardShortcut("?", modifiers: [])
            ForEach(Array(Destination.quickShortcuts.enumerated()), id: \.offset) { _, item in
                Button("") { navigate(to: item.dest) }
                    .keyboardShortcut(item.key, modifiers: .command)
            }
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }

    /// The "?" cheat-sheet: every window shortcut on one card.
    @ViewBuilder
    private var shortcutHelpOverlay: some View {
        if showShortcutHelp {
            ZStack {
                Color.black.opacity(0.22)
                    .ignoresSafeArea()
                    .onTapGesture { showShortcutHelp = false }
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("Keyboard shortcuts", systemImage: "keyboard")
                            .font(.headline)
                        Spacer()
                        Button { showShortcutHelp = false } label: { Label("Clear", systemImage: "xmark.circle.fill").labelStyle(.iconOnly) }
                            .buttonStyle(.plain).foregroundStyle(.secondary)
                    }
                    Divider()
                    shortcutRow("⌘K", "Command palette — jump anywhere, run anything")
                    shortcutRow("⌘\\", "Swap back to the previous screen")
                    shortcutRow("⌘[  ⌘]", "Back / forward through your location history")
                    shortcutRow("⌥⌘[", "In an open case: back to the list of cases")
                    ForEach(Array(Destination.quickShortcuts.enumerated()), id: \.offset) { _, item in
                        shortcutRow("⌘\(item.key.character)", item.dest.shortcutLabel)
                    }
                    shortcutRow("?", "Show this card")
                }
                .padding(18)
                .platformFrame(width: 420)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                .shadow(radius: 24)
            }
            .transition(.opacity)
        }
    }

    private func shortcutRow(_ keys: String, _ what: String) -> some View {
        HStack(spacing: 12) {
            Text(keys)
                .font(.callout.monospaced().weight(.semibold))
                .frame(width: 70, alignment: .leading)
            Text(what).font(.callout).foregroundStyle(.secondary)
            Spacer()
        }
    }

    @ViewBuilder
    private var paletteOverlay: some View {
        // W1-7 — the palette predates the module matrix; its switch defaults on.
        if showPalette && ProductModuleFlags.isEnabled(.commandPalette) {
            ZStack(alignment: .top) {
                Color.black.opacity(0.22)
                    .ignoresSafeArea()
                    .onTapGesture { showPalette = false }
                CommandPaletteView(
                    isPresented: $showPalette,
                    onSelect: handlePaletteTarget
                )
                .padding(.top, 90)
            }
            .transition(.opacity)
        }
    }

    /// Open a folder picker directly from the palette, register it, and jump
    /// to Sources — the whole "add source" flow in one keyboard-driven pass.
    private func addFolderFromPalette() { showAddFolder = true }

    /// D-10 — the single router for everything a palette entry or menu item
    /// can do. Destructive entries never reach `.action` here: the catalog
    /// (test-enforced) targets them at a Settings anchor, so the type-to-
    /// confirm sheet in Settings remains the only trigger for the erase.
    private func handlePaletteTarget(_ target: PaletteTarget) {
        switch target {
        case .screen(let dest):
            navigate(to: dest)
        case .settingsAnchor(let anchor):
            pendingSettingsAnchor = anchor
            navigate(to: .settings)
        case .action(.addFolder):
            addFolderFromPalette()
        case .action(.ingestAll):
            Task { await appState.ingestAllRoots() }
        case .action(.openWorkflowTemplates):
            showWorkflowTemplates = true
        case .action:
            // Every other PaletteActionID maps to a screen or an anchor in
            // the catalog; reaching here means catalog and router drifted.
            break
        }
    }

    // MARK: Detail router

    @ViewBuilder
    private var detail: some View {
        switch selection ?? .home {
        case .home:         HomeView(onNavigate: { navigate(to: $0) })
        // Navigation merge: Ask lives in Search (scope §3). Both share one position in this switch, so
        // the scope the person chose survives switching between finding words and asking.
        case .ask, .search:
            // Hard-frame to the REAL viewport. On macOS 26 the split-view
            // detail can propose a pathological size to non-scroll content
            // (measured: 210×1698 for a 850×630 viewport), which pushed the
            // Ask composer/header off-window. GeometryReader reports the actual
            // available area; pinning the Search area to it makes the layout
            // immune to whatever the container proposes.
            GeometryReader { g in
                SearchAreaView(mode: (selection ?? .search) == .ask ? .ask : .find, onNavigate: { navigate(to: $0) })
                    .frame(width: g.size.width, height: g.size.height)
            }
        // The Evidence and Outputs areas host the existing screens as sections; an old destination opens
        // its section (Sources, Library, … / Saved answers, Notebook, …).
        case .evidence, .sources, .library, .completeness, .live:
            // GUI walk 2026-11-13 D2 — pinned like Ask: the banners above the Sources list (a case no longer in the
            // ledger, a failed read) reported their narrow-probe height and the screen was drawn above the window.
            ViewportPinned { EvidenceAreaView(section: (selection ?? .evidence).evidenceSection, onNavigate: { navigate(to: $0) }) }
        case .outputs, .answers, .saved, .notebook, .handoff:
            OutputsAreaView(section: (selection ?? .outputs).outputsSection, onNavigate: { navigate(to: $0) })
        case .moreTools:    MoreToolsView(onNavigate: { navigate(to: $0) })
        // Track B (2026-12-09): screens that showed the same idea are one screen each, the former screens its parts; an old
        // destination opens its part. One position in this switch per merged screen, so moving between parts keeps it.
        case .timeline, .history, .story:
            MergedScreenView(screen: .timeline, part: selection ?? .timeline, onNavigate: { navigate(to: $0) })
        case .dossier, .explore, .connections:
            MergedScreenView(screen: .people, part: selection ?? .dossier, onNavigate: { navigate(to: $0) })
        case .review, .insights, .changes, .findings, .assertions:
            MergedScreenView(screen: .attention, part: selection ?? .review, onNavigate: { navigate(to: $0) })
        case .work, .workCenter, .registers:
            MergedScreenView(screen: .work, part: selection ?? .work, onNavigate: { navigate(to: $0) })
        case .dataLab:      DataLabView()
        case .workspaces:   WorkspacesView()
        // Pinned to the real viewport like Ask: on macOS 26 their content's height grew the split view and
        // the screen was drawn above the window (agent UI run on 82127048). Pinning EVERY screen pushed
        // Work Center's and Knowledge's own columns under the sidebar (run on 8de27cf8), so only these are.
        case .matrix:       GeometryReader { g in CrossDocumentMatrixView().frame(width: g.size.width, height: g.size.height, alignment: .topLeading) }
        case .compareDocs:  StructuredComparisonView()
        case .fundFlow:     FundFlowView()
        case .emailThreads: EmailThreadsView()
        case .reasoning:    GeometryReader { g in ReasoningStudioView().frame(width: g.size.width, height: g.size.height, alignment: .topLeading) }
        case .hypotheses:   ACHMatrixView()
        case .hrStudio:     WorkplaceStudioView()
        case .privilegeStudio: PrivilegeLogStudioView()
        case .siuStudio:    SIUStudioView()
        case .faStudio:     ForensicStudioView()
        case .jnStudio:     JournalistStudioView()
        case .rsStudio:     ResearcherStudioView()
        case .gnStudio:     GenealogistStudioView()
        case .ccStudio:     PackGatedScreen(dest: .ccStudio) { CreatorStudioView() }
        case .inStudio:     BinderStudioView()
        case .dsStudio:     DisputeFileStudioView()
        case .sopBoard:     ComplianceBoardView()
        case .transcripts:  TranscriptsView()
        case .knowledge:    KnowledgeView()
        case .audit:        AuditView()
        case .verifyReceipt: ReceiptVerifierView()
        case .authenticity: AuthenticityView()
        case .citations:    CitationBuilderView()
        case .freshness:    FreshnessView()
        case .trends:       TrendsView()
        case .query:        QueryView()
        case .caseload:     CaseloadView()
        // D2 — the open case (and its map) pinned to the real viewport, like Ask.
        case .cases:        ViewportPinned { CasesView() }
        case .convert:      ConvertView()
        case .redaction:    RedactionView()
        case .guide:        GuideView(onNavigate: { navigate(to: $0) })
        case .sutra:        SutraView()
        case .settings:     SettingsView(anchor: $pendingSettingsAnchor)
        }
    }

}

// MARK: - Viewport pin

/// GUI walk 2026-11-13 D2 — a detail surface hard-framed to the real viewport (the Ask fix, as one helper). On macOS 26
/// the split view's detail sizes its content with narrow probes; a surface whose own parts are not in a scroll view then
/// reports the height its wrapping text needs at that width (about 2,800 pt for the case map) and is drawn above and
/// below the window. The GeometryReader passes no minimum or ideal size upwards, and the content is laid out at exactly
/// the size it is given, top-aligned.
struct ViewportPinned<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        #if os(macOS)
        GeometryReader { g in
            content().frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
        }
        #else
        // iPhone and iPad: the navigation stack sizes the screen itself (the pinning above is the Mac's answer to a
        // macOS 26 split-view sizing bug). Pinned here, a screen taller than a phone — text that may not shrink — fought
        // the fixed height and the slide-in's layout never settled (2026-12-27).
        content().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        #endif
    }
}


// MARK: - Below the toolbar

/// GUI walk 2026-12-09 (1) — on macOS 26 the split view's detail column laid its stack from the window's top edge, under
/// the toolbar: whatever was first (the "Online mode is off" bar, the header search field, a merged screen's name and part
/// picker) was drawn under it. This pads the view's top by exactly how far it starts above the window's content layout
/// rect (AppKit's area below the title bar and toolbar) — 0 when it already starts below, so nothing moves twice.
struct BelowWindowToolbar: ViewModifier {
    @State private var overlap: CGFloat = 0
    func body(content: Content) -> some View {
        content
            .padding(.top, overlap)
            // Measured on the padded view: its top does not move with the padding, so the measure is stable.
            .background(ToolbarOverlapReader(overlap: $overlap))
    }

    /// How far a view whose top is at `viewTop` (window coordinates, origin bottom-left) starts above `layoutTop`.
    nonisolated static func overlap(viewTop: CGFloat, layoutTop: CGFloat) -> CGFloat {
        max(0, (viewTop - layoutTop).rounded())
    }
}

#if os(macOS)
private struct ToolbarOverlapReader: NSViewRepresentable {
    @Binding var overlap: CGFloat
    func makeNSView(context: Context) -> ReaderView {
        let v = ReaderView()
        v.report = { value in if overlap != value { overlap = value } }
        return v
    }
    func updateNSView(_ nsView: ReaderView, context: Context) {
        nsView.report = { value in if overlap != value { overlap = value } }
        nsView.measure()
    }

    final class ReaderView: NSView {
        var report: ((CGFloat) -> Void)?
        private var observers: [NSObjectProtocol] = []
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observers.forEach { NotificationCenter.default.removeObserver($0) }
            observers = []
            guard let window else { return }
            for name in [NSWindow.didResizeNotification, NSWindow.didEnterFullScreenNotification, NSWindow.didExitFullScreenNotification] {
                observers.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.measure() }
                })
            }
            measure()
        }
        override func layout() { super.layout(); measure() }
        func measure() {
            guard let window else { return }
            let value = BelowWindowToolbar.overlap(viewTop: convert(bounds, to: nil).maxY, layoutTop: window.contentLayoutRect.maxY)
            DispatchQueue.main.async { [weak self] in self?.report?(value) }
        }
        deinit { observers.forEach { NotificationCenter.default.removeObserver($0) } }
    }
}
#else
/// iPhone and iPad have no window toolbar to measure: nothing overlaps.
private struct ToolbarOverlapReader: View {
    @Binding var overlap: CGFloat
    var body: some View { Color.clear }
}
#endif

// MARK: - Sidebar row

/// A single navigation item. Selected state slides a brand-tinted pill
/// (via matchedGeometryEffect) and fills the icon chip with the brand
/// gradient; hover lifts a subtle highlight. Icon pops on selection.
private struct SidebarRow: View {
    let dest: Destination
    let isSelected: Bool
    let namespace: Namespace.ID
    /// Optional presentation overrides — used by the Stage 7 primary rows so a
    /// destination can show a work-oriented label ("Projects", "Files",
    /// "Outputs") without renaming the destination globally.
    var labelOverride: String? = nil
    var iconOverride: String? = nil
    let onTap: () -> Void
    @State private var hovering = false

    private var label: String { labelOverride ?? dest.title }
    private var icon: String { iconOverride ?? dest.icon }

    #if os(macOS)
    private var showsShortcutHint: Bool { true }
    #else
    /// ⌘1–⌘9 work with an iPad keyboard; an iPhone has none, so the hints are hidden there.
    @Environment(\.horizontalSizeClass) private var sizeClass
    private var showsShortcutHint: Bool { sizeClass != .compact }
    #endif

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .scaledFont(12, weight: .semibold)
                    .foregroundStyle(isSelected ? .white : Theme.brand)
                    .frame(width: 26, height: 26)
                    .background(iconChip)
                    .symbolEffect(.bounce, value: isSelected)
                    .accessibilityHidden(true)   // decorative: the row's name is read; VoiceOver read "Grid View", "Inbox"
                Text(label)
                    .font(.callout.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                Spacer(minLength: 0)
                if let hint = dest.shortcutHint, showsShortcutHint {
                    Text(hint)
                        .font(.caption2.monospaced())
                        .foregroundStyle(isSelected ? .secondary : .tertiary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(rowBackground)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("\(label) — \(dest.blurb)\(dest.shortcutHint.map { "  (\($0))" } ?? "")")
        .onHover { h in
            withAnimation(.easeOut(duration: 0.12)) { hovering = h }
        }
    }

    @ViewBuilder
    private var iconChip: some View {
        if isSelected {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Theme.brandGradient())
                .shadow(color: Theme.brand.opacity(0.35), radius: 4, y: 1)
        } else {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Theme.brand.opacity(0.10))
        }
    }

    @ViewBuilder
    private var rowBackground: some View {
        if isSelected {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.brand.opacity(0.12))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Theme.brand.opacity(0.22), lineWidth: 1)
                )
                .matchedGeometryEffect(id: "sidebarSelection", in: namespace)
        } else if hovering {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        }
    }
}

// MARK: - Command palette (⌘K)

/// ⌘K command palette. The keyboard-first way to reach any screen, Settings
/// group, or top action without touching the sidebar — the pattern
/// popularized by Linear / Raycast / Superhuman. D-10: entries and matching
/// come from PaletteCatalog, so "delete", "sop", or "subtitles" find the
/// feature by real-life words, ranked (title prefix > word > fuzzy >
/// keyword). Enter runs the top hit, ↑/↓ move, Esc closes.
private struct CommandPaletteView: View {
    @Binding var isPresented: Bool
    let onSelect: (PaletteTarget) -> Void

    @State private var query = ""
    @State private var highlighted = 0
    @FocusState private var fieldFocused: Bool

    /// The catalog is static; build once per palette open.
    private let allEntries = PaletteCatalog.visibleEntries()

    private var filtered: [PaletteEntry] {
        PaletteCatalog.matches(query: query, in: allEntries)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Jump to a screen or run a command…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .focused($fieldFocused)
                    .onSubmit(runHighlighted)
                #if os(macOS)
                keycap("esc")   // keyboard hints: the Mac's
                #endif
            }
            .padding(14)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        if filtered.isEmpty {
                            Text("No matches")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 24)
                        } else {
                            // UI journey 2026-10-30, D2: rows were identified by their INDEX, so when the
                            // list changed under a query the view at index 0 kept showing the earlier
                            // entry ("Home") while Return ran the real first match. Identity is the
                            // entry's own id; scrolling targets it too.
                            ForEach(Array(filtered.enumerated()), id: \.element.id) { idx, entry in
                                paletteRow(entry, index: idx).id(entry.id)
                            }
                        }
                    }
                    .padding(8)
                }
                .frame(maxHeight: 340)
                .onChange(of: highlighted) { _, new in
                    guard filtered.indices.contains(new) else { return }
                    withAnimation(.easeOut(duration: 0.12)) { proxy.scrollTo(filtered[new].id, anchor: .center) }
                }
            }
        }
        .platformFrame(width: 560)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.primary.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.3), radius: 30, y: 12)
        .onAppear {
            highlighted = 0
            // A single same-tick focus claim loses the responder race when
            // another field (header search) is first responder at open time.
            // Claim now, then re-assert after the overlay is installed and
            // once more after AppKit settles the previous responder's resign.
            fieldFocused = true
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(60))
                guard isPresented else { return }
                fieldFocused = true
                try? await Task.sleep(for: .milliseconds(180))
                guard isPresented else { return }
                fieldFocused = true
            }
        }
        .onChange(of: query) { _, _ in highlighted = 0 }
        .onKeyPress(.downArrow) { move(1); return .handled }
        .onKeyPress(.upArrow) { move(-1); return .handled }
        .onKeyPress(.escape) { isPresented = false; return .handled }
    }

    private func paletteRow(_ entry: PaletteEntry, index: Int) -> some View {
        Button { run(entry) } label: {
            HStack(spacing: 10) {
                Image(systemName: entry.icon)
                    .frame(width: 22)
                    .foregroundStyle(Theme.brand)
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.title).font(.callout.weight(.medium))
                    Text(entry.subtitle).font(.caption2).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                #if os(macOS)
                if index == highlighted { keycap("return") }
                #endif
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                index == highlighted ? Theme.brand.opacity(0.14) : Color.clear,
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func keycap(_ text: String) -> some View {
        Text(text)
            .font(.caption2.monospaced())
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
    }

    private func move(_ delta: Int) {
        let n = filtered.count
        guard n > 0 else { return }
        highlighted = (highlighted + delta + n) % n
    }

    private func runHighlighted() {
        guard filtered.indices.contains(highlighted) else { return }
        run(filtered[highlighted])
    }

    private func run(_ entry: PaletteEntry) {
        isPresented = false
        onSelect(entry.target)
    }
}

// MARK: - Persona picker (first-run "choose your focus")

/// §1.1 — the persistent strip shown while the app runs on the sample ledger.
/// iPhone/iPad: the sample banner at the top of a split-view column, below its navigation bar, so the column's own
/// content makes room for it. On the Mac it sits above the split view (RootView.bannerAndMain) and this does nothing.
struct SampleBannerInColumn: ViewModifier {
    var enabled = true

    func body(content: Content) -> some View {
        #if os(macOS)
        content
        #else
        // iPhone: the banner steps aside while the keyboard is up (no room for it and the field being typed in). Inside
        // the inset, so the column keeps one identity — a branch around the content rebuilt the screen and Ask took
        // the focus back at once (Done did not put the keyboard away, 2026-12-27).
        content.safeAreaInset(edge: .top, spacing: 0) {
            if enabled, SampleArchiveMode.isActive, !(PlatformDevice.isPhone && PlatformKeyboard.shared.isVisible) {
                SampleArchiveBanner()
            }
        }
        #endif
    }
}

struct SampleArchiveBanner: View {
    #if os(macOS)
    private let compact = false
    #else
    /// iPhone: one short line, so the banner does not take a fifth of the screen. Decided by the device, never by the
    /// size class: the banner sits above the split view, and following a size class that flips while a screen slides in
    /// changed its height mid-layout and the layout never settled (2026-12-27).
    private var compact: Bool { PlatformDevice.isPhone }
    #endif

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles").accessibilityHidden(true)   // decorative
            Text(compact
                 ? "Sample archive \u{2014} your own documents are untouched."
                 : "Sample archive \u{2014} you\u{2019}re exploring bundled example documents in a separate library. Your own documents and answers are untouched.")
                .font(compact ? .caption : .callout)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button("Back to my archive") { SampleArchiveMode.exit() }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Color.purple.opacity(0.14))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sample archive mode. Your own documents are untouched.")
    }
}


/// W2-7 — the ledger is encrypted and this Mac does not hold its key: ask for the recovery key.
/// Nothing is opened, created or overwritten until a key that opens the ledger is entered.
struct RecoveryKeyView: View {
    @Environment(AppState.self) private var appState
    let message: String
    @State private var text = ""
    @State private var note: String?
    @State private var working = false

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "lock.shield").scaledFont(40, weight: .light).foregroundStyle(.tint)
            Text("Enter your library's recovery key").font(.title2.bold())
            Text(message).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .frame(maxWidth: 520).fixedSize(horizontal: false, vertical: true)
            TextField("XXXX-XXXX-XXXX-…", text: $text)
                .font(.system(.body, design: .monospaced))
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 520)
                .onSubmit(unlock)
            if let note { Text(note).font(.caption).foregroundStyle(.red) }
            Button(working ? "Opening…" : "Open Library", action: unlock)
                .keyboardShortcut(.defaultAction)
                .disabled(working || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Text("The recovery key was shown in Settings ▸ Your data ▸ Encryption on the Mac where the library was set up. Without it the library cannot be read.")
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 520)
        }
        .padding(40)
        .platformFrame(minWidth: 820, minHeight: 520)
    }

    private func unlock() {
        working = true; note = nil
        Task {
            note = await appState.unlockLedger(recoveryText: text)
            working = false
        }
    }
}

// MARK: - Window frame clamp (UI journey 2026-10-30, D1)

/// The first launch opened a window 1100 × 2343 pt on a 956 pt screen — the content's proposed
/// height became the frame, and the first screen's controls sat below the display. Whatever the
/// cause (a restored frame or min-height pressure from the split view's detail), a window must fit
/// the screen it opens on: when this view joins a window whose frame exceeds the screen's visible
/// frame, the frame is fitted to it (and re-checked when the screen changes). Nothing else about
/// the window is touched; the person can still resize or zoom.
#if os(macOS)
struct WindowFrameClamp: NSViewRepresentable {
    func makeNSView(context: Context) -> ClampView { ClampView() }
    func updateNSView(_ nsView: ClampView, context: Context) {}

    final class ClampView: NSView {
        private var observer: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            Self.fit(window)
            observer.map { NotificationCenter.default.removeObserver($0) }
            observer = NotificationCenter.default.addObserver(forName: NSWindow.didChangeScreenNotification, object: window, queue: .main) { note in
                guard let w = note.object as? NSWindow else { return }
                MainActor.assumeIsolated { Self.fit(w) }
            }
            // UI run i: in the sample case the window grew to 1 394 pt AFTER launch (the banner and strip
            // arrive with the ready phase), so the launch-time fit missed it. Fit on every resize that
            // leaves the screen; a resize that stays on-screen is untouched (`fit` returns at once).
            resizeObserver.map { NotificationCenter.default.removeObserver($0) }
            resizeObserver = NotificationCenter.default.addObserver(forName: NSWindow.didResizeNotification, object: window, queue: .main) { note in
                guard let w = note.object as? NSWindow else { return }
                MainActor.assumeIsolated { Self.fit(w) }
            }
        }

        private var resizeObserver: NSObjectProtocol?

        deinit {
            observer.map { NotificationCenter.default.removeObserver($0) }
            resizeObserver.map { NotificationCenter.default.removeObserver($0) }
        }

        /// True while `fit` is setting a frame: `setFrame` posts didResize synchronously, which calls `fit` again.
        private static var fitting = false

        /// Fit `window` inside its screen's visible frame when it is taller or wider than that frame — never below the
        /// window's minimum size, and never re-entered from the resize it causes. On a screen smaller than the content's
        /// minimum (RootView asks for 1040 × 640) the fitted frame is pushed back to the minimum and the resize calls `fit`
        /// again; CI 2026-12-07 lost the test host while drawing RootView off-screen on the hosted runner's display.
        /// The last frame `fit` set and when, per window: a window pushed straight back over the screen's edge is not
        /// fitted again within a second (the CI loop), and is fitted again on a later, separate resize.
        private static var lastFit: [ObjectIdentifier: (frame: NSRect, at: Date)] = [:]

        /// GUI walk 2026-12-08: the window's own `contentMinSize` is not a floor — SwiftUI reported the whole content height
        /// (1,909 pt on a 956 pt laptop screen) and the window, held to it, ran past the screen's bottom with Save off-screen.
        /// The floor is the size the root content asks for (`.platformFrame(minWidth: 1040, minHeight: 640)`).
        static let declaredMinimum = NSSize(width: 1040, height: 640)

        static func fit(_ window: NSWindow) {
            guard !fitting, let screen = window.screen ?? NSScreen.main else { return }
            let visible = screen.visibleFrame
            var frame = window.frame
            guard frame.height > visible.height || frame.width > visible.width
                    || frame.minY < visible.minY || frame.maxY > visible.maxY else { return }
            let key = ObjectIdentifier(window)
            if let last = lastFit[key], Date().timeIntervalSince(last.at) < 1, frame != last.frame { return }
            let minimum = window.frameRect(forContentRect: NSRect(origin: .zero, size: declaredMinimum)).size
            frame.size.height = max(min(frame.height, visible.height), min(frame.height, minimum.height))
            frame.size.width = max(min(frame.width, visible.width), min(frame.width, minimum.width))
            frame.origin.y = max(visible.minY, min(frame.origin.y, visible.maxY - frame.height))
            frame.origin.x = max(visible.minX, min(frame.origin.x, visible.maxX - frame.width))
            guard frame != window.frame else { return }
            fitting = true
            defer { fitting = false }
            lastFit[key] = (frame, Date())
            window.setFrame(frame, display: true, animate: false)
        }
    }
}
#else
/// iPhone and iPad windows always fit their screen: nothing to clamp.
struct WindowFrameClamp: View {
    var body: some View { Color.clear }
}
#endif
