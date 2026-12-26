//
//  CaseMapVersionBar.swift
//  Kalsmritikosh
//
//  Map history (owner 2026-12-10: "there should be a map change view … as it progress the map update"). While a version is
//  open on the map (read-only), this bar steps through every version of the case — earlier and later (⌥⌘← and ⌥⌘→), or the
//  slider — saying when each was recorded, by whom and what made it; "Show what changed" draws the changes on the map (from
//  the version before, or from the version to now); "Put the cards back as they were" and "Save this version as a view" add a
//  new version and change no record. While changes from a version to now are shown on the live map, a short bar says so.
//

import SwiftUI
import os

struct CaseMapVersionBar: View {
    let map: CaseMapWorkspaceModel
    let history: CaseHistoryService?
    let service: CaseMapService?
    let actor: String
    @State private var slider: Double = 0
    @State private var confirmRestore = false

    private var index: Int? { map.versionIndex }
    private var current: CaseMapVersion? { index.flatMap { map.versions.indices.contains($0) ? map.versions[$0] : nil } }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Button { step(-1) } label: { Label("Earlier version", systemImage: "chevron.left") }
                    .keyboardShortcut(.leftArrow, modifiers: [.option, .command])
                    .disabled(reason: (index ?? 0) <= 0 ? "This is the first version." : nil)
                    .help("Opens the version recorded before this one (⌥⌘←).")
                    .accessibilityIdentifier("case.map.version.earlier")
                if map.versions.count > 1 {
                    Slider(value: $slider, in: 0...Double(max(1, map.versions.count - 1)), step: 1) { editing in
                        if !editing { open(Int(slider.rounded())) }
                    }
                    .frame(minWidth: 140, maxWidth: 320)
                    .accessibilityLabel("Version")
                    .accessibilityValue(position)
                    .accessibilityIdentifier("case.map.version.slider")
                }
                Button { step(1) } label: { Label("Later version", systemImage: "chevron.right") }
                    .keyboardShortcut(.rightArrow, modifiers: [.option, .command])
                    .disabled(reason: (index ?? map.versions.count) >= map.versions.count - 1 ? "This is the newest version." : nil)
                    .help("Opens the version recorded after this one (⌥⌘→).")
                    .accessibilityIdentifier("case.map.version.later")
                Text(position).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
            }
            .labelStyle(.titleAndIcon)
            if let v = current {
                Text(line(v)).font(.caption).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("case.map.version.what")
            }
            HStack(spacing: 8) {
                Toggle("Show what changed", isOn: Binding(get: { map.diff != nil }, set: { on in
                    map.showDiff(on ? index.flatMap { map.diffFor($0) } : nil)
                    if on, map.diff == nil { map.notice = map.diffBase == .parent ? "This is the first version: there is nothing before it to compare with." : "The case now has not been read yet." }
                }))
                .toggleStyle(.platformCheckbox)
                .help("Draws on the map what changed: added in green, withdrawn as faded ghosts in red, changed in amber (hover for what), and a faint arrow from where a moved card was.")
                Picker("From", selection: Binding(get: { map.diffBase }, set: { b in
                    map.diffBase = b
                    if map.diff != nil, let i = index { map.showDiff(map.diffFor(i)) }
                })) {
                    Text("the version before").tag(CaseMapWorkspaceModel.DiffBase.parent)
                    Text("this version to now").tag(CaseMapWorkspaceModel.DiffBase.now)
                }
                .pickerStyle(.menu).fixedSize()
                .help("Compare this version with the one recorded before it, or with the case as it is now.")
                Spacer()
                Button("Put the cards back as they were") { confirmRestore = true }
                    .disabled(reason: history == nil ? "The library isn't open yet." : (map.liveProjection?.isClosed == true ? "The case is closed." : nil))
                    .help("Moves the case's cards back to where they were in this version. It is recorded as a new version and Undo puts them back; no record changes.")
                    .accessibilityIdentifier("case.map.version.restore")
                Button("Save this version as a view") { Task { if let history { await map.saveVersionAsView(history: history, repository: service?.repository, actor: actor) } } }
                    .disabled(reason: history == nil ? "The library isn't open yet." : nil)
                    .help("Saves a view of the Overview showing only the items this version had that are still in the case.")
                    .accessibilityIdentifier("case.map.version.saveView")
            }
            .controlSize(.small)
        }
        .padding(8)
        .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("case.map.versionBar")
        .task(id: map.history?.summary.id) { await loadIfNeeded() }
        .confirmationDialog("Put the cards back as they were in this version?", isPresented: $confirmRestore) {
            Button("Put the cards back") {
                Task { if let history { await map.restoreVersionPlaces(history: history, service: service, actor: actor) } }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Only the places of the cards change, and this is recorded as a new version. Records, links and decisions stay as they are. Undo puts the cards back where they are now.")
        }
    }

    private var position: String {
        guard let i = index, !map.versions.isEmpty else { return "" }
        return "Version \(i + 1) of \(map.versions.count)"
    }

    private func line(_ v: CaseMapVersion) -> String {
        let s = v.summary
        // GUI walk 2026-12-12: in the interface language (the version's kind and counts are stored as data, not words).
        let what = s.trigger?.displaySummary ?? String(localized: "history.summary.unrecorded", defaultValue: "What made it was not recorded (an earlier version).", table: "Shell", bundle: L10n.bundle, comment: "Map history: a version from before what made each version was counted.")
        let who = s.trigger.map { $0.actors.isEmpty ? s.recordedBy : $0.actors.joined(separator: ", ") } ?? s.recordedBy
        let when = s.recordedAt.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(L10n.locale))
        return "\(when) · \(s.kind.displayLabel)\(s.name.map { " “\($0)”" } ?? "") · \(who) · \(what)"
    }

    private func step(_ delta: Int) {
        guard let history else { return }
        Task { await map.stepVersion(delta, history: history); slider = Double(map.versionIndex ?? 0) }
    }

    private func open(_ i: Int) {
        guard let history else { return }
        Task { await map.openVersion(i, history: history); slider = Double(map.versionIndex ?? 0) }
    }

    private func loadIfNeeded() async {
        guard let history else { return }
        if map.versions.isEmpty || !map.versions.contains(where: { $0.id == map.history?.summary.id }) {
            do { map.versions = try await history.versions(caseID: map.caseID) } catch {
                KalsmritikoshLog.ui.error("Versions not read: \(error.localizedDescription, privacy: .public)")
                map.error = String(localized: "The versions could not be read: \(error.localizedDescription)", bundle: L10n.bundle)
            }
            if let h = map.history { map.openHistory(h) }   // finds its place among the versions
        }
        slider = Double(map.versionIndex ?? 0)
    }
}

/// Map history — while changes from a version to now are shown on the live map: what is shown, and a way to hide them.
struct CaseMapLiveDiffBar: View {
    let map: CaseMapWorkspaceModel
    var body: some View {
        if let d = map.diff, !map.isHistorical {
            HStack(spacing: 8) {
                Label("Showing what changed from \(d.fromLabel) to now on the map.", systemImage: "clock.arrow.circlepath")
                    .font(.caption).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Hide changes") { map.showDiff(nil) }.controlSize(.small)
                    .accessibilityIdentifier("case.map.hideChanges")
            }
            .padding(6)
            .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
        }
    }
}
