//
//  DisabledReason.swift
//  Kalsmritikosh
//
//  §6.9 — a disabled action always carries an intelligible reason and a direct remedy, readable by hover
//  and by VoiceOver; an empty screen says which of the five things is true (no files, unreadable files,
//  files outside the case scope, insufficient evidence, pending review, blocked export) and offers the
//  next step. Shared so screens do not each invent their own wording.
//

import SwiftUI

public extension View {
    /// Disable the control while `reason` is non-nil, and say why and what to do: as the tooltip, as the
    /// accessibility value and hint. With `reason == nil` the view is unchanged, apart from `help` — the
    /// tooltip for the enabled control (one tooltip, so the reason never competes with it).
    @ViewBuilder
    func disabled(reason: String?, remedy: String? = nil, help: String? = nil) -> some View {
        if let reason {
            let text = remedy.map { "\(reason) \($0)" } ?? reason
            self.disabled(true)
                .help(text)
                .accessibilityValue("Unavailable: \(reason)")
                .accessibilityHint(remedy ?? "")
        } else if let help {
            self.help(help)
        } else {
            self
        }
    }
}

/// The five (plus one) reasons a screen can be empty, each with its own words and next step.
public nonisolated enum EmptyStateKind: Sendable, Equatable {
    case noFiles
    case unreadableFiles(count: Int)
    case outsideScope(available: Int)
    case insufficientEvidence
    case pendingReview(count: Int)
    case blockedExport(reason: String)

    public var title: String {
        switch self {
        case .noFiles: return String(localized: "No documents yet", bundle: L10n.bundle)
        case .unreadableFiles: return String(localized: "Documents added, but none could be read", bundle: L10n.bundle)
        case .outsideScope: return String(localized: "Documents exist, but none are in this case’s scope", bundle: L10n.bundle)
        case .insufficientEvidence: return String(localized: "The evidence does not settle this", bundle: L10n.bundle)
        case .pendingReview: return String(localized: "Results are waiting for your review", bundle: L10n.bundle)
        case .blockedExport: return String(localized: "Export is blocked", bundle: L10n.bundle)
        }
    }

    public var message: String {
        switch self {
        case .noFiles:
            return String(localized: "Add a folder in Evidence ▸ Sources. Files are read where they are; nothing is moved or copied.", bundle: L10n.bundle)
        case .unreadableFiles(let n):
            return String(localized: "\(n) files failed to read — see Needs attention in Evidence ▸ Sources for each reason (format kept but not read, password, corrupt file, scan without text, text recognition failed) and press Read again.", bundle: L10n.bundle)
        case .outsideScope(let n):
            return String(localized: "\(n) documents are in the workspace but not in this case. Press “Review new documents” in Professional Jobs and confirm the scope preview.", bundle: L10n.bundle)
        case .insufficientEvidence:
            return String(localized: "No passage in the documents in scope supports an answer. Nothing is guessed; the closest passages are shown so you can judge, and Missing Proof lists what would settle it.", bundle: L10n.bundle)
        case .pendingReview(let n):
            return String(localized: "\(n) results must be reviewed and saved before they count or can be carried into the report.", bundle: L10n.bundle)
        case .blockedExport(let reason):
            return String(localized: "\(reason) Nothing was written.", bundle: L10n.bundle)
        }
    }

    public var symbol: String {
        switch self {
        case .noFiles: return "folder.badge.plus"
        case .unreadableFiles: return "doc.badge.ellipsis"
        case .outsideScope: return "scope"
        case .insufficientEvidence: return "questionmark.folder"
        case .pendingReview: return "checklist"
        case .blockedExport: return "lock.doc"
        }
    }

    public var remedy: (title: String, destination: Destination)? {
        switch self {
        case .noFiles, .unreadableFiles: return (String(localized: "Open Evidence ▸ Sources", bundle: L10n.bundle), .sources)
        case .outsideScope: return nil   // shown beside “Review new documents” itself
        case .insufficientEvidence: return (String(localized: "Open Findings ▸ Missing Proof", bundle: L10n.bundle), .findings)
        case .pendingReview: return (String(localized: "Open Review", bundle: L10n.bundle), .review)
        case .blockedExport: return nil
        }
    }
}

extension EmptyStateKind {
    /// For a screen that reads the ledger and found nothing: the document reason, when one is true —
    /// nothing added (`noFiles`), or files added and every one failed to read (`unreadableFiles`).
    /// nil when something was read or reading is still under way; the screen then keeps its own words
    /// (its emptiness has another cause, e.g. no payments among documents that were read).
    nonisolated static func ledgerReason(_ p: AppState.IngestProgress) -> EmptyStateKind? {
        if p.filesTotal == 0 { return .noFiles }
        let read = p.filesDone - p.filesFailed
        if read == 0 && p.filesFailed > 0 && !p.parsing { return .unreadableFiles(count: p.filesFailed) }
        return nil
    }
}

/// An empty ledger-reading screen: the shared empty state when no documents were added or none could be
/// read, otherwise the screen's own empty content.
struct LedgerEmptyState<Fallback: View>: View {
    @Environment(AppState.self) private var appState
    @State private var kind: EmptyStateKind?
    @State private var checked = false
    private let fallback: Fallback

    init(@ViewBuilder fallback: () -> Fallback) {
        self.fallback = fallback()
    }

    var body: some View {
        Group {
            if let kind {
                EmptyStateView(kind)
            } else if checked {
                fallback
            } else {
                Color.clear
            }
        }
        .task {
            kind = EmptyStateKind.ledgerReason(await appState.ingestProgress())
            checked = true
        }
    }
}

/// The shared empty state: which of the reasons is true, and the way out.
public struct EmptyStateView: View {
    let kind: EmptyStateKind
    var detail: String? = nil

    public init(_ kind: EmptyStateKind, detail: String? = nil) {
        self.kind = kind
        self.detail = detail
    }

    public var body: some View {
        ContentUnavailableView {
            Label(kind.title, systemImage: kind.symbol)
        } description: {
            VStack(spacing: 4) {
                Text(kind.message)
                if let detail { Text(detail).font(.caption) }
            }
        } actions: {
            if let remedy = kind.remedy {
                Button(remedy.title) { SurfaceOpener.open(remedy.destination) }
                    .accessibilityIdentifier("empty.remedy")
            }
        }
        .accessibilityIdentifier("empty.\(kindID)")
    }

    private var kindID: String {
        switch kind {
        case .noFiles: return "noFiles"
        case .unreadableFiles: return "unreadableFiles"
        case .outsideScope: return "outsideScope"
        case .insufficientEvidence: return "insufficientEvidence"
        case .pendingReview: return "pendingReview"
        case .blockedExport: return "blockedExport"
        }
    }
}
