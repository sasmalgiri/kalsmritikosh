//
//  DeepLink.swift
//  Kalsmritikosh
//
//  W1-5 — links to passages that work from any app:
//    kalsmritikosh://document/<uuid>                 open the document
//    kalsmritikosh://document/<uuid>?quote=<text>    open it at that passage
//    kalsmritikosh://case/<uuid>                     open the case (CS2: in its own professional context, read from the ledger)
//  Opening a link that points at something no longer in this archive says so;
//  links never reveal content by themselves (they carry the id and the quote
//  the user copied, nothing else).
//
//  The `kalsmritikosh` URL scheme must be registered in the target's Info
//  (URL Types) for macOS to route links here — an owner step in Xcode.
//

import Foundation
import os

public nonisolated enum DeepLink: Equatable, Sendable {
    case document(id: UUID, quote: String?)
    /// CS2 — a case, opened in its own recorded professional context (never the person's current preferences).
    case caseFile(id: UUID)

    public static let scheme = "kalsmritikosh"

    public var url: URL? {
        switch self {
        case .document(let id, let quote):
            var c = URLComponents()
            c.scheme = Self.scheme
            c.host = "document"
            c.path = "/" + id.uuidString
            if let q = quote?.trimmingCharacters(in: .whitespacesAndNewlines), !q.isEmpty {
                c.queryItems = [URLQueryItem(name: "quote", value: String(q.prefix(500)))]
            }
            return c.url
        case .caseFile(let id):
            var c = URLComponents()
            c.scheme = Self.scheme
            c.host = "case"
            c.path = "/" + id.uuidString
            return c.url
        }
    }

    public init?(url: URL) {
        guard url.scheme?.lowercased() == Self.scheme,
              let c = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        switch c.host?.lowercased() {
        case "document":
            let raw = c.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard let id = UUID(uuidString: raw) else { return nil }
            self = .document(id: id, quote: c.queryItems?.first(where: { $0.name == "quote" })?.value)
        case "case":
            let raw = c.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard let id = UUID(uuidString: raw) else { return nil }
            self = .caseFile(id: id)
        default:
            return nil
        }
    }
}

extension AppState {

    /// Handle a `kalsmritikosh://` link: open the source at the passage, or explain why not.
    public func handleDeepLink(_ url: URL) async {
        guard ProductModuleFlags.isEnabled(.deepLinks) else {
            deepLinkMessage = String(localized: "Links to passages are switched off. Turn on “Links to passages” in Settings ▸ Modules.", bundle: L10n.bundle)
            return
        }
        guard let link = DeepLink(url: url) else {
            deepLinkMessage = String(localized: "This link is not an Investigations Made Easy link this version understands.", bundle: L10n.bundle)
            return
        }
        switch link {
        case .document(let id, let quote):
            let known: Bool
            do { known = try await objects?.load(id: id) != nil } catch {
                KalsmritikoshLog.app.error("Deep link: document lookup failed: \(error.localizedDescription, privacy: .public)")
                known = false
            }
            guard known else {
                deepLinkMessage = String(localized: "This document is not in this archive. It may have been removed, or the link came from another Mac.", bundle: L10n.bundle)
                KalsmritikoshLog.app.info("Deep link to missing document \(id.uuidString, privacy: .public)")
                return
            }
            // S14 (SRC-01) — the pinned path: the version the document was read from, checked; otherwise the passage from
            // the ledger with the reason (never a newer or changed file presented as the cited one).
            switch await CitedSourceOpening.resolve(self, objectID: id, quote: quote) {
            case .viewer(let target): deepLinkTarget = target
            case .passage(let opened): deepLinkPassage = opened
            }
        case .caseFile(let id):
            await openCaseLink(id)
        }
    }

    /// CS2 — open a case from a link: its professional context is resolved by case id from the ledger first (so the window
    /// opens in the case's own profession, assignment and country, not the person's current preferences); the case id is
    /// then handed to the screens (RootView takes the person to Cases, which opens it). A case not in this library, or one
    /// this person may not open, is refused with a reason. Passage links still never change the screen.
    func openCaseLink(_ id: UUID) async {
        guard let contexts = caseContexts else {
            deepLinkMessage = String(localized: "The library isn't open yet.", bundle: L10n.bundle)
            return
        }
        do {
            _ = try await contexts.resolve(caseID: id)
            deepLinkCaseID = id
        } catch CaseContextError.caseNotFound {
            deepLinkMessage = String(localized: "This case is not in this library. It may have been erased, or the link came from another Mac.", bundle: L10n.bundle)
        } catch {
            KalsmritikoshLog.app.error("Deep link: the case could not be opened: \(error.localizedDescription, privacy: .public)")
            deepLinkMessage = String(localized: "This case could not be opened: \(error.localizedDescription)", bundle: L10n.bundle)
        }
    }

    /// Put a link to a passage on the pasteboard.
    public func copyLink(objectID: UUID, quote: String?) {
        guard ProductModuleFlags.isEnabled(.deepLinks),
              let url = DeepLink.document(id: objectID, quote: quote).url else { return }
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
        #endif
    }
}

#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif
