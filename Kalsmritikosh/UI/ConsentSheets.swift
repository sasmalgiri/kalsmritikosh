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
//  Audit 2026-12-15 (every sheet from which an action can ask for an AI permission): the hosts are the case's Ask
//  panel, the story-of-a-topic sheet (Library), the Investigate sheets (Ask, Saved questions), Online tools (Sources),
//  the tool hub, the import queue, the case map's method review (two places), draw-the-story and tools panel, and a
//  job's result. Where a sheet closes and then starts the AI work (Run job now, Look for conflicts with AI) the work
//  starts after the sheet has gone (onDismiss), so the root presents. Regression test:
//  LovableProgramTests/everyAIStartingSheetHostsThePermissionSheets.
//

import SwiftUI
import Observation
import os

/// The sheets that host the permission sheets themselves, in the order they appeared. Every open nested host presents
/// them (the walked behaviour of 9844803d: a host whose sheet slot is taken by an inner sheet simply cannot show it, and
/// the inner host does); the window root presents them only while no nested host is open (it could not: its window
/// already has a sheet). Only the innermost open host — or the root when none is open — may DECLINE when its copy is
/// dismissed, so a copy that could not be shown never answers "Not now" for the person. Audit 2026-12-15: hosts can
/// nest (the case's Ask panel opens the Investigate sheet). A first version (8a6fda26) let only the innermost host
/// present; the consent walk on it showed no sheet and a declined case read, so presenting went back to every host.
@MainActor
@Observable
final class ConsentSheetHosts {
    static let shared = ConsentSheetHosts()
    private(set) var open: [UUID] = []
    var nestedOpen: Int { open.count }
    var innermost: UUID? { open.last }
    func opened(_ id: UUID) {
        open.removeAll { $0 == id }; open.append(id)
        KalsmritikoshLog.ui.debug("Permission-sheet host opened (\(self.open.count, privacy: .public) open)")
    }
    func closed(_ id: UUID) {
        open.removeAll { $0 == id }
        KalsmritikoshLog.ui.debug("Permission-sheet host closed (\(self.open.count, privacy: .public) open)")
    }

    /// Whether a host presents the permission sheets now: every nested host; the root only while no nested host is open.
    nonisolated static func presents(nested: Bool, nestedOpen: Int) -> Bool { nested || nestedOpen == 0 }

    /// Whether a host's dismissal may decline the pending request: the innermost nested host; the root only while no
    /// nested host is open.
    nonisolated static func declines(nested: Bool, host: UUID?, innermost: UUID?) -> Bool {
        nested ? (host != nil && host == innermost) : innermost == nil
    }
}

struct ConsentSheets: ViewModifier {
    /// true: this copy sits in a sheet (presented over it); false: the window root.
    var nested = false
    @State private var hostID = UUID()

    func body(content: Content) -> some View {
        content
            .sheet(item: outbound) { preview in OutboundConsentSheet(preview: preview) }
            .sheet(item: caseRead) { request in CaseReadConsentSheet(request: request) }
            .sheet(item: importAI) { request in ImportAIConsentSheet(request: request) }
            .sheet(item: archiveQuestion) { request in ArchiveQuestionConsentSheet(request: request) }
            .onAppear { if nested { ConsentSheetHosts.shared.opened(hostID) } }
            .onDisappear { if nested { ConsentSheetHosts.shared.closed(hostID) } }
    }

    private var active: Bool { ConsentSheetHosts.presents(nested: nested, nestedOpen: ConsentSheetHosts.shared.nestedOpen) }
    private var mayDecline: Bool { ConsentSheetHosts.declines(nested: nested, host: hostID, innermost: ConsentSheetHosts.shared.innermost) }

    /// AI split AI-49 — once per question asked outside a case.
    private var archiveQuestion: Binding<ArchiveQuestionConsentRequest?> {
        Binding(get: { active ? ArchiveQuestionConsent.shared.pending : nil },
                set: { if mayDecline, $0 == nil, ArchiveQuestionConsent.shared.pending != nil { ArchiveQuestionConsent.shared.resolve(allow: false) } })
    }

    private var outbound: Binding<OutboundPreview?> {
        Binding(get: { active ? OutboundConsent.shared.pending : nil },
                set: { if mayDecline, $0 == nil, OutboundConsent.shared.pending != nil { OutboundConsent.shared.resolve(allow: false) } })
    }

    private var caseRead: Binding<CaseReadConsentRequest?> {
        Binding(get: { active ? CaseReadConsent.shared.pending : nil },
                set: { if mayDecline, $0 == nil, CaseReadConsent.shared.pending != nil { CaseReadConsent.shared.resolve(allow: false) } })
    }

    private var importAI: Binding<ImportAIConsentRequest?> {
        Binding(get: { active ? ImportAIConsent.shared.pending : nil },
                set: { if mayDecline, $0 == nil, ImportAIConsent.shared.pending != nil { ImportAIConsent.shared.resolve(allow: false) } })
    }
}
