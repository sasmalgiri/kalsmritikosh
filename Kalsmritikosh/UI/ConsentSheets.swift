//
//  ConsentSheets.swift
//  Kalsmritikosh
//
//  The three permission sheets of the main window, as one modifier: O-5 (nothing goes online without the
//  outbound sheet), plan A (once per case, no case document goes to the AI without it) and AI-36 (once
//  per import). Moved out of KalsmritikoshApp's modifier chain, which grew past what the CI type-checker
//  (Xcode 26) resolves in time.
//
//  GUI walk 2026-12-15 (candidate 6985bbe0): since L2 (43d84a66) "Ask about this case" is a sheet of the case
//  screen. A macOS window shows one sheet at a time, and a sheet asked for by the window's root while another
//  sheet is up never appears — the case's permission sheet was never shown and the question waited forever at
//  "Reconstructing from your archive…". A sheet that can ask for a permission hosts the permission sheets itself
//  (`ConsentSheets(nested: true)`, presented over it); while one is open the root's copies stand down.
//

import SwiftUI
import Observation

/// How many sheets that host the permission sheets themselves are open (the case's Ask panel). While one is,
/// the window root does not try to present them (it could not: its window already has a sheet).
@MainActor
@Observable
final class ConsentSheetHosts {
    static let shared = ConsentSheetHosts()
    private(set) var nestedOpen = 0
    func opened() { nestedOpen += 1 }
    func closed() { nestedOpen = max(0, nestedOpen - 1) }

    /// Whether a host presents the permission sheets now: a nested host always; the root only while no nested
    /// host is open.
    nonisolated static func presents(nested: Bool, nestedOpen: Int) -> Bool { nested || nestedOpen == 0 }
}

struct ConsentSheets: ViewModifier {
    /// true: this copy sits in a sheet (presented over it); false: the window root.
    var nested = false

    func body(content: Content) -> some View {
        content
            .sheet(item: outbound) { preview in OutboundConsentSheet(preview: preview) }
            .sheet(item: caseRead) { request in CaseReadConsentSheet(request: request) }
            .sheet(item: importAI) { request in ImportAIConsentSheet(request: request) }
            .sheet(item: archiveQuestion) { request in ArchiveQuestionConsentSheet(request: request) }
            .onAppear { if nested { ConsentSheetHosts.shared.opened() } }
            .onDisappear { if nested { ConsentSheetHosts.shared.closed() } }
    }

    private var active: Bool { ConsentSheetHosts.presents(nested: nested, nestedOpen: ConsentSheetHosts.shared.nestedOpen) }

    /// AI split AI-49 — once per question asked outside a case.
    private var archiveQuestion: Binding<ArchiveQuestionConsentRequest?> {
        Binding(get: { active ? ArchiveQuestionConsent.shared.pending : nil },
                set: { if active, $0 == nil, ArchiveQuestionConsent.shared.pending != nil { ArchiveQuestionConsent.shared.resolve(allow: false) } })
    }

    private var outbound: Binding<OutboundPreview?> {
        Binding(get: { active ? OutboundConsent.shared.pending : nil },
                set: { if active, $0 == nil, OutboundConsent.shared.pending != nil { OutboundConsent.shared.resolve(allow: false) } })
    }

    private var caseRead: Binding<CaseReadConsentRequest?> {
        Binding(get: { active ? CaseReadConsent.shared.pending : nil },
                set: { if active, $0 == nil, CaseReadConsent.shared.pending != nil { CaseReadConsent.shared.resolve(allow: false) } })
    }

    private var importAI: Binding<ImportAIConsentRequest?> {
        Binding(get: { active ? ImportAIConsent.shared.pending : nil },
                set: { if active, $0 == nil, ImportAIConsent.shared.pending != nil { ImportAIConsent.shared.resolve(allow: false) } })
    }
}
