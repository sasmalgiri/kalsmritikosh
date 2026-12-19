//
//  CitedSourceOpening.swift
//  Kalsmritikosh
//
//  SRC-01 / SRC-08 (smart-map S2, 2026-11-08) — the ONE way a surface opens a citation. Ask citation chips, the
//  case file (chronology, return to source), contradictions, history, fund flow, drafts, case search and the map
//  all call `resolve`, which goes through CitedSourceResolver: the cited version opens (its kept copy, or the
//  file only when its bytes are the cited ones), or the cited passage is shown from the ledger with the reason
//  the version is unavailable. A surface never opens "the object's current file" on its own.
//

import SwiftUI
import os

enum CitedSourceOpening {

    enum Result {
        /// Open the source viewer on this file (its `versionNote` labels a kept older version).
        case viewer(CitationOpenTarget)
        /// Show the cited passage from the ledger, with why the cited version itself cannot be opened.
        case passage(OpenedSource)
    }

    @MainActor
    static func resolve(_ appState: AppState, objectID: UUID, sourceVersionID: UUID? = nil,
                        quote: String?, focus: String? = nil, blockID: UUID? = nil) async -> Result {
        let trimmed = quote?.trimmingCharacters(in: .whitespacesAndNewlines)
        let q = (trimmed?.isEmpty ?? true) ? nil : trimmed
        var note = CitedSourceResolver.Unavailable.missingOriginal.label
        if let db = appState.database {
            // S14 (SRC-08): a cited place the viewer cannot go to (a cell, an image region, a time in a recording) is said.
            // S14 part 3: a recording opens at the cited time, an image shows the cited region, a PDF opens at the page.
            var locator: SourceLocator?
            // Unified path AI-33 (owner 2026-11-22) — not tested yet. A citation with no block (an Ask
            // citation carries a document and its quote) goes through the SourceLocationResolver: the
            // block holding the quote gives the exact place; else the whole document opens.
            var blockID = blockID
            if blockID == nil {
                let located = await appState.sourceLocationResolver(quote: q)
                    .locate(citation: VerifiedAnswer.Citation(objectID: objectID, snippet: q ?? ""))
                if located != .wholeDocument {
                    blockID = await appState.quotedBlockID(objectID: objectID, quote: q)
                    KalsmritikoshLog.ui.info("Cited source: opens at \(CitedSourceLocation.describe(located), privacy: .public)")
                }
            }
            if let blockID {
                do { locator = try await CitedSourceResolver.locator(blockID: blockID, database: db) } catch {
                    KalsmritikoshLog.ui.error("Cited source: locator not read: \(error.localizedDescription, privacy: .public)")
                }
            }
            do {
                switch try await CitedSourceResolver.resolve(sourceVersionID: sourceVersionID, objectID: objectID, database: db,
                                                             ledgerURL: db.url, vault: appState.evidenceVault, actor: InvestigatorProfile.name) {
                case .open(let url, let versionNote):
                    // ALCOA ALC-11 — an original opened while a case is open is in that case's view log (the id only).
                    if let caseID = appState.accessCaseID {
                        await CaseAccessLog.note(db, caseID: caseID, kind: .originalOpened, subject: sourceVersionID ?? objectID, actor: InvestigatorProfile.name)
                    }
                    let ext = url.pathExtension
                    let placeNote = locator.flatMap { CitedSourceResolver.unsupportedLocatorNote($0, fileExtension: ext) }
                    let label = [placeNote, versionNote].compactMap { $0 }.joined(separator: " ")
                    return .viewer(CitationOpenTarget(url: url, objectID: objectID, quote: q, focus: focus, versionNote: label.isEmpty ? nil : label,
                                                      place: locator.flatMap { CitedSourceResolver.showablePlace($0, fileExtension: ext) }))
                case .unavailable(let why):
                    let placeNote = locator.flatMap { CitedSourceResolver.unsupportedLocatorNote($0) }
                    note = [why.label, placeNote].compactMap { $0 }.joined(separator: " ")
                }
            } catch {
                KalsmritikoshLog.ui.error("Cited source open failed: \(error.localizedDescription, privacy: .public)")
                note = String(localized: "The cited version could not be checked (\(error.localizedDescription)); the cited passage is shown from the library.", bundle: L10n.bundle)
            }
        }
        return .passage(OpenedSource(citation: VerifiedAnswer.Citation(objectID: objectID, snippet: q ?? ""), note: note))
    }
}

/// The cited passage from the ledger, under the reason its version cannot be opened (SRC-08).
struct CitedPassageSheet: View {
    let opened: OpenedSource
    let onDone: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if let note = opened.note {
                Label(note, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(10)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("citation.source.unavailable")
            }
            EvidenceViewer(citation: opened.citation)
            HStack { Spacer(); Button("Close", action: onDone).keyboardShortcut(.cancelAction) }.padding(10)
        }
    }
}

/// S14 (SRC-01) — a cited source opened through the pinned path inside a navigation link or a sheet that used to show
/// the object's current file: the version the document was read from (checked), labelled when older, or the passage
/// from the ledger with the reason the version cannot be opened.
struct PinnedSourceView: View {
    @Environment(AppState.self) private var appState
    let objectID: UUID
    var sourceVersionID: UUID? = nil
    let quote: String?
    var focus: String? = nil
    var blockID: UUID? = nil
    @State private var result: CitedSourceOpening.Result?

    var body: some View {
        Group {
            switch result {
            case .viewer(let target)?:
                VStack(spacing: 0) {
                    if let note = target.versionNote {
                        Label(note, systemImage: "clock.arrow.circlepath").font(.callout).foregroundStyle(.orange)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(10)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("citation.source.versionNote")
                    }
                    SourceViewer(url: target.url, koID: target.objectID, quote: target.quote, focus: target.focus, place: target.place)
                }
            case .passage(let opened)?:
                VStack(spacing: 0) {
                    if let note = opened.note {
                        Label(note, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(.orange)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(10)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("citation.source.unavailable")
                    }
                    EvidenceViewer(citation: opened.citation)
                }
            case nil:
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task(id: objectID) {
            result = await CitedSourceOpening.resolve(appState, objectID: objectID, sourceVersionID: sourceVersionID,
                                                      quote: quote, focus: focus, blockID: blockID)
        }
    }
}
