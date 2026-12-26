//
//  MacSpatialEditing.swift
//  Kalsmritikosh
//
//  Owner 2026-12-17 (3D editing before release): the Mac's record menu, carrying and full screen for the 3D map. Every
//  change goes through the paths the 2D map and the details already use — nothing new is written to the ledger's shape:
//    • Pin / Unpin and Move: CaseMapWorkspaceModel.togglePin / move (case_map_layout + its audited layout events). A record
//      carried in 3D lands on its own depth lane; its home-plane position is turned back into the 2D position (the inverse
//      of the fit the 3D map drew from), so the 2D map moves with it — one layout, Undo included.
//    • Hide from this view: CaseMapWorkspaceModel.hide (a view filter; nothing in the case changes).
//    • Link to… and a record dropped on another: the existing link editor (nothing is linked until the person saves).
//    • Add note: a case note (CaseFileRepository.addJournal, kind .note) whose reference names the record
//      ("record:<key>"); the map draws it beside the record.
//    • Mark disputed: on a record, a case note saying so with the person's reason ("disputed:<key>"), drawn as a
//      "challenges" line and shown as "Disputed" on the record; on a line the person drew, the audited revision of that line
//      to certainty "doubtful" with the reason (CaseMapRepository.reviseLink — the earlier line is kept, withdrawn).
//  Refused, with the reason in the menu: a recorded (historical) state, a closed case, a collapsed group.
//    • Full screen: the same 3D map in its own window, entered into macOS full screen; Esc or "Exit full screen" closes it.
//

#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif
import SwiftUI

/// The host menu entries of the Mac 3D map.
enum MacSpatialMenu {
    static let pin = "pin", hide = "hide", note = "note", dispute = "dispute", link = "link"

    /// Why nothing may be changed from the 3D map now (nil: it may).
    @MainActor static func readOnlyReason(map: CaseMapWorkspaceModel, projection: CaseMapProjection) -> String? {
        if map.isHistorical { return MacSpatialText.t("map3d.edit.history", "A recorded state is read-only") }
        if projection.isClosed { return MacSpatialText.t("map3d.edit.closed", "The case is closed") }
        return nil
    }

    @MainActor static func items(for id: SpatialID, mapping: MacSpatialMapping, map: CaseMapWorkspaceModel,
                                 projection: CaseMapProjection) -> [SpatialMenuItem] {
        let locked = readOnlyReason(map: map, projection: projection)
        if let nid = mapping.nodeOf[id] {
            let pinned = map.displayPlacements[nid]?.pinned ?? false
            return [
                SpatialMenuItem(id: pin, title: pinned ? MacSpatialText.t("map3d.edit.unpin", "Unpin") : MacSpatialText.t("map3d.edit.pin", "Pin"),
                                systemImage: pinned ? "pin.slash" : "pin", enabled: locked == nil && map.displayPlacements[nid] != nil, note: locked),
                SpatialMenuItem(id: hide, title: MacSpatialText.t("map3d.edit.hide", "Hide from this view"), systemImage: "eye.slash",
                                enabled: !map.isHistorical, note: map.isHistorical ? locked : nil),
                SpatialMenuItem(id: note, title: MacSpatialText.t("map3d.edit.note", "Add note…"), systemImage: "note.text.badge.plus",
                                enabled: locked == nil, note: locked),
                SpatialMenuItem(id: dispute, title: MacSpatialText.t("map3d.edit.dispute", "Mark disputed…"), systemImage: "exclamationmark.bubble",
                                enabled: locked == nil, note: locked),
                SpatialMenuItem(id: link, title: MacSpatialText.t("map3d.edit.link", "Link to…"), systemImage: "link",
                                enabled: map.canStartLink(from: nid), note: map.canStartLink(from: nid) ? nil : locked)
            ]
        }
        if let lid = mapping.linkOf[id], let l = projection.link(lid) {
            let own = l.origins.first?.kind == .investigatorLink
            let why = locked ?? (own ? nil : MacSpatialText.t("map3d.edit.disputeOwnOnly", "Only a line drawn by hand can be marked doubtful; add a note to a record instead"))
            return [SpatialMenuItem(id: dispute, title: MacSpatialText.t("map3d.edit.disputeLine", "Mark doubtful…"), systemImage: "exclamationmark.bubble",
                                    enabled: why == nil && l.certainty != .doubtful, note: why)]
        }
        return []
    }
}

/// A note or dispute being written from the 3D map.
struct MacSpatialEdit: Identifiable, Equatable {
    enum Kind: Equatable { case note(CaseMapNodeID), disputeRecord(CaseMapNodeID), disputeLine(String) }
    let id = UUID()
    let kind: Kind
    let title: String
}

/// The sheet: the record it is about, the note or the reason, Save / Cancel. Nothing is written until Save.
struct MacSpatialEditSheet: View {
    let edit: MacSpatialEdit
    let save: (String) async -> String?
    let cancel: () -> Void
    @State private var text = ""
    @State private var error: String?
    @State private var saving = false

    private var heading: String {
        switch edit.kind {
        case .note: return MacSpatialText.t("map3d.edit.noteTitle", "Note about this item")
        case .disputeRecord: return MacSpatialText.t("map3d.edit.disputeTitle", "Why is this item disputed?")
        case .disputeLine: return MacSpatialText.t("map3d.edit.disputeLineTitle", "Why is this line doubtful?")
        }
    }

    private var explanation: String {
        switch edit.kind {
        case .note: return MacSpatialText.t("map3d.edit.noteNote", "Kept as a case note about this item and drawn beside it. A note is your own record, not documentary support.")
        case .disputeRecord: return MacSpatialText.t("map3d.edit.disputeNote", "Kept as a case note with your reason; the item is shown as disputed. Nothing about the item itself is changed.")
        case .disputeLine: return MacSpatialText.t("map3d.edit.disputeLineNote", "The line is revised to “doubtful” with your reason. The earlier line is kept, withdrawn; Undo puts it back.")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(heading).font(.headline)
            Text(edit.title).font(.callout.weight(.medium)).lineLimit(2)
            Text(explanation).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            TextEditor(text: $text)
                .font(.body)
                .frame(minHeight: 90)
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(.quaternary))
                .accessibilityLabel(heading)
                .accessibilityIdentifier("map3d.edit.text")
            if let error { Text(error).font(.caption).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button(MacSpatialText.t("map3d.cancel", "Cancel"), role: .cancel) { cancel() }.keyboardShortcut(.cancelAction)
                Button(MacSpatialText.t("map3d.edit.save", "Save")) {
                    saving = true
                    Task {
                        error = await save(text)
                        saving = false
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(saving || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("map3d.edit.save")
            }
        }
        .padding(16)
        .platformFrame(width: 420)
    }
}

// MARK: - Full screen

#if os(macOS)
/// The 3D map in its own window, in macOS full screen. One per case map; Esc, the button or closing the window leaves it.
@MainActor
final class MacSpatialFullScreen: NSObject, NSWindowDelegate {
    private static var open: [ObjectIdentifier: MacSpatialFullScreen] = [:]
    private let key: ObjectIdentifier
    private weak var map: CaseMapWorkspaceModel?
    private var window: NSWindow?

    private init(map: CaseMapWorkspaceModel) {
        self.key = ObjectIdentifier(map)
        self.map = map
    }

    static func isOpen(_ map: CaseMapWorkspaceModel) -> Bool { open[ObjectIdentifier(map)] != nil }

    static func show<Content: View>(map: CaseMapWorkspaceModel, title: String, @ViewBuilder content: () -> Content) {
        if let existing = open[ObjectIdentifier(map)] { existing.window?.makeKeyAndOrderFront(nil); return }
        let me = MacSpatialFullScreen(map: map)
        let frame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let w = NSWindow(contentRect: frame, styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
                         backing: .buffered, defer: false)
        w.title = title
        w.isReleasedWhenClosed = false
        w.collectionBehavior.insert(.fullScreenPrimary)
        w.contentView = NSHostingView(rootView: content())
        w.delegate = me
        me.window = w
        open[me.key] = me
        map.spatialFullScreen = true
        w.makeKeyAndOrderFront(nil)
        w.toggleFullScreen(nil)
    }

    static func close(_ map: CaseMapWorkspaceModel) {
        open[ObjectIdentifier(map)]?.window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        map?.spatialFullScreen = false
        window?.contentView = nil
        Self.open[key] = nil
    }
}
#else
/// iPhone and iPad: the 3D map presented full screen over the app; the same calls as the Mac's window.
@MainActor
final class MacSpatialFullScreen {
    private static var open: [ObjectIdentifier: UIViewController] = [:]

    static func isOpen(_ map: CaseMapWorkspaceModel) -> Bool { open[ObjectIdentifier(map)] != nil }

    static func show<Content: View>(map: CaseMapWorkspaceModel, title: String, @ViewBuilder content: () -> Content) {
        let key = ObjectIdentifier(map)
        guard open[key] == nil, let presenter = PlatformAlert.topViewController() else { return }
        let host = DismissReportingHost(rootView: AnyView(content())) { [weak map] in
            map?.spatialFullScreen = false
            open[key] = nil
        }
        host.modalPresentationStyle = .fullScreen
        host.title = title
        open[key] = host
        map.spatialFullScreen = true
        presenter.present(host, animated: true)
    }

    static func close(_ map: CaseMapWorkspaceModel) {
        open[ObjectIdentifier(map)]?.dismiss(animated: true)
    }

    /// A hosting controller that reports when it has been dismissed (by the close button or the system).
    private final class DismissReportingHost: UIHostingController<AnyView> {
        private let onDismiss: () -> Void
        init(rootView: AnyView, onDismiss: @escaping () -> Void) {
            self.onDismiss = onDismiss
            super.init(rootView: rootView)
        }
        @available(*, unavailable) required init?(coder: NSCoder) { return nil }
        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            if isBeingDismissed { onDismiss() }
        }
    }
}
#endif
