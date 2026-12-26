//
//  SpatialMapStrings.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner instructions 2026-12-15, 3D kit §5 (access and localisation) — every word the shared 3D map shows or speaks.
//  The shared code has no catalogue of its own: each host fills this from ITS catalogue (Mac: Localizable through
//  L10n.bundle; iPhone/iPad: Viewer through ViewerText), in all eleven interface languages. Record titles, verbs, bases
//  and reasons are the host's own words inside the snapshot, never translated or rewritten here.
//

import Foundation

public struct SpatialMapStrings {
    // The shell (stage 1).
    public let surfaceLabel: String
    public let unavailable: String
    public let retry: String
    // Controls (§5).
    public let fit: String
    public let focus: String
    public let back: String
    public let trace: String
    public let showAll: String
    public let zoomIn: String
    public let zoomOut: String
    public let labels: String
    public let depth: String
    public let autoOrbit: String
    public let pauseOrbit: String
    public let list: String
    public let view3D: String
    public let openSource: String
    /// "Drag to orbit · Scroll to zoom · Shift-drag to pan" (the platform's own words).
    public let hint: String
    /// The legend line: depth separates objects for viewing only.
    public let depthNote: String
    /// The keyboard commands while the map has focus.
    public let keyboardHelp: String
    // The candidate list for an ambiguous tap.
    public let chooseTitle: String
    public let cancel: String
    // A selected connection (§4.4): from, verb, to, basis, source version, status, reason.
    public let from: String
    public let relationship: String
    public let to: String
    public let basis: String
    public let sourceVersion: String
    public let noVersion: String
    public let status: String
    public let reason: String
    public let records: String
    public let connections: String
    public let nodeState: (SpatialNodeState) -> String
    public let linkState: (SpatialLinkState) -> String
    /// "Trace of P-42: 6 records, 7 connections" (the active scope while a trace is isolated).
    public let traceScope: (_ title: String, _ records: Int, _ connections: Int) -> String
    /// The touch View menu's spoken name (iPhone/iPad hosts; the Mac's standard chrome has no such menu).
    public var viewMenu: String?
    /// "Showing 150 of 2,000 records and 290 of 4,000 connections" (a focused subset is drawn; stage 7).
    public let subsetScope: (_ shownRecords: Int, _ totalRecords: Int, _ shownConnections: Int, _ totalConnections: Int) -> String
    /// Draw the next step of records around the same centre.
    public let showMore: String
    /// Owner 2026-12-17 (3D editing): the words of the record menu and of carrying a record. Hosts set their translations.
    public var arrange = SpatialArrangeStrings()
    /// Owner 2026-12-18: the map's own switch for the high-detail models ("High detail") and its tooltip. Hosts set their
    /// translations; the switch is the same local preference as Settings (off by default).
    public var highDetail = "High detail"
    public var highDetailHelp = "Detailed models for accounts, rupee debits, statement pages, references and supported reversals, with a caution marker beside missing, held or disputed records"

    public init(surfaceLabel: String, unavailable: String, retry: String, fit: String, focus: String, back: String,
                trace: String, showAll: String, zoomIn: String, zoomOut: String, labels: String, depth: String,
                autoOrbit: String, pauseOrbit: String, list: String, view3D: String, openSource: String, hint: String,
                depthNote: String, keyboardHelp: String, chooseTitle: String, cancel: String, from: String,
                relationship: String, to: String, basis: String, sourceVersion: String, noVersion: String, status: String,
                reason: String, records: String, connections: String,
                nodeState: @escaping (SpatialNodeState) -> String, linkState: @escaping (SpatialLinkState) -> String,
                traceScope: @escaping (String, Int, Int) -> String, subsetScope: @escaping (Int, Int, Int, Int) -> String,
                showMore: String, viewMenu: String? = nil) {
        self.surfaceLabel = surfaceLabel; self.unavailable = unavailable; self.retry = retry
        self.fit = fit; self.focus = focus; self.back = back; self.trace = trace; self.showAll = showAll
        self.zoomIn = zoomIn; self.zoomOut = zoomOut; self.labels = labels; self.depth = depth
        self.autoOrbit = autoOrbit; self.pauseOrbit = pauseOrbit; self.list = list; self.view3D = view3D
        self.openSource = openSource; self.hint = hint; self.depthNote = depthNote; self.keyboardHelp = keyboardHelp
        self.chooseTitle = chooseTitle; self.cancel = cancel; self.from = from; self.relationship = relationship
        self.to = to; self.basis = basis; self.sourceVersion = sourceVersion; self.noVersion = noVersion
        self.status = status; self.reason = reason; self.records = records; self.connections = connections
        self.nodeState = nodeState; self.linkState = linkState; self.traceScope = traceScope
        self.subsetScope = subsetScope; self.showMore = showMore
        self.viewMenu = viewMenu
    }

    /// A connection read aloud and listed: "P-42 → Reverses → R-19" (an undirected one with a two-way arrow).
    public func linkName(_ f: SpatialLinkFacts) -> String {
        "\(f.from) \(f.directed ? "→" : "↔") \(f.verb) \(f.directed ? "→" : "↔") \(f.to)"
    }
}

/// The words of the record menu and of carrying a record in the 3D map (owner 2026-12-17). English defaults; each host
/// passes its catalogue's translations.
public struct SpatialArrangeStrings {
    /// The menu's spoken name and title ("Actions").
    public var menu: String
    /// Shown while a carried record is over empty space ("Move here").
    public var moveHere: String
    /// Shown while a carried record is over another ("Link to P-42").
    public var linkTo: (String) -> String
    /// The hint for holding and carrying.
    public var hint: String
    /// Closes the menu.
    public var close: String

    public init(menu: String = "Actions", moveHere: String = "Move here", linkTo: @escaping (String) -> String = { "Link to \($0)" },
                hint: String = "Hold a record to pick it up · drop it on another to link", close: String = "Close") {
        self.menu = menu; self.moveHere = moveHere; self.linkTo = linkTo; self.hint = hint; self.close = close
    }
}
