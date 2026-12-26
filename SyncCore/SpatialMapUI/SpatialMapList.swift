//
//  SpatialMapList.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner instructions 2026-12-15, 3D kit §5 (access) and §4.4 — the equivalent navigable list of the 3D map and the
//  panels drawn over it:
//    • SpatialMapList: exactly the records and connections the map shows (the same snapshot, so the same filters and the
//      same isolated trace), in one stable reading order (SpatialNavigation.order), with the same selection, each
//      connection's direction, evidence basis and status, and the same actions (Select, Focus, Trace, Open source).
//      Text styles follow Dynamic Type; state is always written out (never colour alone).
//    • accessibilityRows: the same rows as VoiceOver children of the 3D surface (names, values, actions, the selected
//      trait), in the same order.
//    • SpatialSelectionCard: what the selected record says, or for a connection: from, verb, to, basis, source version,
//      status and reason, with Focus, Trace and Open source.
//    • SpatialCandidateList: the items under an ambiguous tap, nearest first, each selectable; Cancel.
//

import SwiftUI

/// One row of the list (a record or a connection), with the words it is read with.
struct SpatialRow: Identifiable {
    let id: SpatialID
    let name: String
    let value: String
    let isLink: Bool
    let selected: Bool
    let symbol: String
}

extension SpatialMapStrings {
    func nodeValue(_ n: SpatialNode) -> String {
        [n.subtitle, nodeState(n.state), n.reason].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    func linkValue(_ f: SpatialLinkFacts) -> String {
        var parts = [linkState(f.state)]
        if !f.reason.isEmpty { parts.append(f.reason) }
        if let b = f.basis.first { parts.append(basis + ": " + b) }
        parts.append(sourceVersion + ": " + (f.sourceVersions.isEmpty ? noVersion : f.sourceVersions.joined(separator: ", ")))
        return parts.joined(separator: " · ")
    }

    func rows(_ s: SpatialSnapshot) -> [SpatialRow] {
        SpatialNavigation.order(s).compactMap { id in
            if let n = s.node(id) {
                return SpatialRow(id: id, name: n.title, value: nodeValue(n), isLink: false, selected: s.selected == id,
                                  symbol: SpatialMapList.symbol(n.state))
            }
            guard let l = s.link(id) else { return nil }
            let f = SpatialLinkFacts.of(l, in: s)
            return SpatialRow(id: id, name: linkName(f), value: linkValue(f), isLink: true, selected: s.selected == id,
                              symbol: l.state == .established ? (l.directed ? "arrow.right" : "arrow.left.and.right") : "questionmark.circle")
        }
    }
}

struct SpatialMapList: View {
    let strings: SpatialMapStrings
    let snapshot: SpatialSnapshot?
    let scopeLine: String?
    let onIntent: (SpatialIntent) -> Void
    let onFocus: ((SpatialID) -> Void)?
    /// The host's menu entries for a row (owner 2026-12-17): the same choices as the 3D record menu.
    var menuItems: ((SpatialID) -> [SpatialMenuItem])? = nil

    static func symbol(_ s: SpatialNodeState) -> String {
        switch s {
        case .established: return "checkmark.circle"
        case .missing: return "doc.badge.ellipsis"
        case .held: return "pause.circle"
        case .open: return "questionmark.diamond"
        case .restricted: return "lock"
        }
    }

    var body: some View {
        let rows = snapshot.map(strings.rows) ?? []
        List {
            if let scopeLine {
                Label(scopeLine, systemImage: "scope").font(.headline)
            }
            Section(strings.records) {
                ForEach(rows.filter { !$0.isLink }) { row($0) }
            }
            Section(strings.connections) {
                ForEach(rows.filter(\.isLink)) { row($0) }
            }
        }
    }

    private func row(_ r: SpatialRow) -> some View {
        Button { onIntent(.select(r.id)) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: r.symbol).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(r.name).font(.body.weight(r.selected ? .semibold : .regular))
                    Text(r.value).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if r.selected { Image(systemName: "checkmark").accessibilityHidden(true) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            ForEach(menuItems?(r.id) ?? []) { item in
                Button { onIntent(.menu(r.id, item: item.id)) } label: { Label(item.title, systemImage: item.systemImage) }
                    .disabled(!item.enabled)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(r.name)
        .accessibilityValue(r.value)
        .accessibilityAddTraits(r.selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(named: strings.trace) { onIntent(.trace(r.id)) }
        .accessibilityAction(named: strings.openSource) { open(r.id) }
        .accessibilityActions {
            ForEach((menuItems?(r.id) ?? []).filter(\.enabled)) { item in
                Button(item.title) { onIntent(.menu(r.id, item: item.id)) }
            }
        }
    }

    private func open(_ id: SpatialID) {
        guard let s = snapshot, let key = s.node(id)?.origins.first ?? s.link(id)?.basis.first else { return }
        onIntent(.inspectSource(key))
    }

    /// The same rows as VoiceOver children of the 3D surface.
    @ViewBuilder
    static func accessibilityRows(strings: SpatialMapStrings, snapshot: SpatialSnapshot?, onIntent: @escaping (SpatialIntent) -> Void,
                                  onFocus: @escaping (SpatialID) -> Void,
                                  menuItems: ((SpatialID) -> [SpatialMenuItem])? = nil) -> some View {
        let rows = snapshot.map(strings.rows) ?? []
        ForEach(rows) { r in
            Rectangle()
                .accessibilityElement()
                .accessibilityLabel(r.name)
                .accessibilityValue(r.value)
                .accessibilityAddTraits(r.selected ? [.isButton, .isSelected] : .isButton)
                .accessibilityAction { onIntent(.select(r.id)) }
                .accessibilityAction(named: strings.focus) { onFocus(r.id) }
                .accessibilityAction(named: strings.trace) { onIntent(.trace(r.id)) }
                .accessibilityAction(named: strings.openSource) {
                    if let key = snapshot?.node(r.id)?.origins.first ?? snapshot?.link(r.id)?.basis.first { onIntent(.inspectSource(key)) }
                }
                // Owner 2026-12-17: every menu entry the host offers is also a named VoiceOver action of the row.
                .accessibilityActions {
                    ForEach((menuItems?(r.id) ?? []).filter(\.enabled)) { item in
                        Button(item.title) { onIntent(.menu(r.id, item: item.id)) }
                    }
                }
        }
    }
}

struct SpatialSelectionCard: View {
    let strings: SpatialMapStrings
    let snapshot: SpatialSnapshot
    let id: SpatialID
    let isolated: Bool
    let focus: () -> Void
    let trace: () -> Void
    let openSource: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if let l = snapshot.link(id) {
                linkFacts(SpatialLinkFacts.of(l, in: snapshot))
            } else if let n = snapshot.node(id) {
                Text(n.title).font(.title3.weight(.semibold))
                if !n.subtitle.isEmpty { Text(n.subtitle).font(.subheadline).foregroundStyle(.secondary) }
                fact(strings.status, strings.nodeState(n.state))
                if !n.reason.isEmpty { fact(strings.reason, n.reason) }
                actionRow
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    private var actionRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { actions }.fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 8) { actions }
        }
        .padding(.top, 4)
    }

    @ViewBuilder private var actions: some View {
        Button(strings.openSource, action: openSource)
            .buttonStyle(.borderedProminent)
            .disabled(snapshot.node(id)?.origins.first == nil && snapshot.link(id)?.basis.first == nil)
        Button(strings.focus, action: focus).buttonStyle(.bordered)
        if !isolated { Button(strings.trace, action: trace).buttonStyle(.bordered) }
    }

    @ViewBuilder private func linkFacts(_ f: SpatialLinkFacts) -> some View {
        Text(strings.linkName(f)).font(.title3.weight(.semibold))
        fact(strings.status, strings.linkState(f.state))
        if !f.reason.isEmpty { fact(strings.reason, f.reason) }
        actionRow
        Divider()
        fact(strings.from, f.from)
        fact(strings.relationship, f.verb + (f.directed ? " →" : " ↔"))
        fact(strings.to, f.to)
        fact(strings.basis, f.basis.isEmpty ? strings.noVersion : f.basis.joined(separator: "; "))
        fact(strings.sourceVersion, f.sourceVersions.isEmpty ? strings.noVersion : f.sourceVersions.joined(separator: ", "))
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            Text(value).font(.callout).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

struct SpatialCandidateList: View {
    let strings: SpatialMapStrings
    let snapshot: SpatialSnapshot
    let ids: [SpatialID]
    let choose: (SpatialID) -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(strings.chooseTitle).font(.subheadline.weight(.semibold))
            ForEach(ids, id: \.self) { id in
                Button { choose(id) } label: {
                    Text(name(id)).frame(maxWidth: .infinity, minHeight: 28, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Button(strings.cancel, action: cancel).controlSize(.small)
        }
        .padding(10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 9))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(strings.chooseTitle)
    }

    private func name(_ id: SpatialID) -> String {
        if let n = snapshot.node(id) { return n.title }
        if let l = snapshot.link(id) { return strings.linkName(SpatialLinkFacts.of(l, in: snapshot)) }
        return ""
    }
}
