//
//  CaseWorkspaceChrome.swift
//  Kalsmritikosh
//
//  CS6 (owner instructions 2026-12-10, Deep Engineering §8.2) — the case workspace's notice after "Add documents…": the counts
//  stay in view ("10 document(s) added to the case · 1 not read"); each file not read, not taken in or already decided, with
//  its reason, is behind one accessible action ("Which files, and why…"), instead of one long line of names over the map.
//

import SwiftUI

/// The notice of the last "Add documents…" and the receipt it came from (shown while that notice is the case's notice).
struct CaseAddNotice: Equatable {
    let text: String
    let receipt: CaseDocumentsAddReceipt
}

/// "Which files, and why…" — the files of the receipt with their reasons, in a popover (keyboard: Space or Return on the
/// button; VoiceOver: the button's name, then the list).
struct CaseAddNoticeDetailsButton: View {
    let receipt: CaseDocumentsAddReceipt
    /// Gap review E06 — the case, so each file carries its remedy (nil: the list only).
    var model: CaseFileModel? = nil
    @State private var open = false

    var body: some View {
        Button { open.toggle() } label: {
            Label(CaseContextText.text("workspace.added.which", "Which files, and why…"), systemImage: "list.bullet.rectangle")
        }
        .buttonStyle(.platformLink).font(.callout).fixedSize()
        .help(CaseContextText.text("workspace.added.which.help", "Lists each file not read, not taken in or already decided, with its reason."))
        .accessibilityIdentifier("case.output.notice.details")
        .popover(isPresented: $open, arrowEdge: .bottom) { CaseAddNoticeDetails(receipt: receipt, model: model).padding(14).platformFrame(width: 460) }
    }
}

/// The receipt's files and reasons, by group.
struct CaseAddNoticeDetails: View {
    let receipt: CaseDocumentsAddReceipt
    var model: CaseFileModel? = nil

    /// The groups shown, in order: (heading, lines of "name — reason").
    static func groups(_ r: CaseDocumentsAddReceipt) -> [(title: String, lines: [String])] {
        var out: [(String, [String])] = []
        if !r.notRead.isEmpty {
            out.append((CaseContextText.text("workspace.added.group.notRead", "Not read (in the case, counted as not read)"),
                        r.notRead.map { "\($0.name) — \($0.reason)" }))
        }
        if !r.notTakenIn.isEmpty {
            out.append((CaseContextText.text("workspace.added.group.notTakenIn", "Not taken in"), r.notTakenIn.map { "\($0.name) — \($0.reason)" }))
        }
        if !r.alreadyDecided.isEmpty {
            out.append((CaseContextText.text("workspace.added.group.alreadyDecided", "Already decided for this case, left as they are"), r.alreadyDecided))
        }
        return out
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let model {
                    // Gap review E06 — each file with the remedies its reason allows; a decision is said to be one.
                    ImportRepairList(model: model, items: ImportRepair.items(receipt: receipt, excluded: []))
                } else {
                ForEach(Array(Self.groups(receipt).enumerated()), id: \.offset) { _, g in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(g.title).font(.callout.weight(.semibold)).accessibilityAddTraits(.isHeader)
                        ForEach(Array(g.lines.enumerated()), id: \.offset) { _, line in
                            Text(line).font(.callout).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                }
                Text(CaseContextText.text("workspace.added.which.footnote", "A document not read here was not searched, quoted or sent to an AI. Sources ▸ Needs attention can read some of them again."))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: 360)
        .accessibilityIdentifier("case.output.notice.list")
    }
}
