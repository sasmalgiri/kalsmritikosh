//
//  TimelineView.swift
//  Kalsmritikosh
//
//  Vertical event timeline grouped by year/month. Picker selects
//  view scope (global / financial / project / person / company).
//

import SwiftUI
import UniformTypeIdentifiers
import os

public struct TimelineView: View {
    @Environment(AppState.self) private var appState

    @State private var scopeIndex: Int = 0
    @State private var scopeName: String = ""
    @State private var events: [Event] = []
    @State private var loading = false
    /// Phase J.18 — zoom level for the row grouping. The user picks
    /// Day / Month / Year / Decade and the section headers change
    /// accordingly, letting them collapse the same event set across
    /// scales without re-fetching.
    @State private var zoom: ZoomLevel = .month
    /// Phase J.20 — version count per event, polled lazily so the
    /// row's version badge can light up without re-querying on every
    /// scroll.
    @State private var versionCountByEvent: [Event.ID: Int] = [:]
    /// Phase J.20 — when set, opens the version-diff sheet for the
    /// given event.
    @State private var versionSheetEvent: Event?
    /// Phase J.22 — when set, opens the full Event detail sheet.
    @State private var detailSheetEvent: Event?
    /// v50 human-in-loop: events the user soft-excluded, and whether to show them.
    @State private var excludedEvents: [Event] = []
    @State private var showExcluded = false
    /// The scope the shown events were loaded with (the picker can change before Refresh).
    @State private var loadedScope = "Global"
    @State private var exportStatus: String?
    /// Unified path TIME-11 (owner 2026-11-22, round 2) — not tested yet. Events without a trustworthy date, ordered by
    /// evidence only (references in their words, position in their source); no date is written.
    @State private var undatedOrder: UndatedOrder.Result?

    public enum ZoomLevel: String, CaseIterable, Identifiable {
        case day, month, year, decade
        public var id: String { rawValue }
        public var label: String {
            switch self {
            case .day:    return "Day"
            case .month:  return "Month"
            case .year:   return "Year"
            case .decade: return "Decade"
            }
        }
    }

    private let scopes = ["Global", "Financial", "Project", "Person", "Company"]

    public init() {}

    /// AI split AI-49 — the AI's dated events (quote checked) first; the rule-read events below are hints.
    private var aiPicture: some View {
        VStack(spacing: 6) {
            AIPictureBlock(lens: .events, limit: 5)
            RuleHintBanner(what: "the events and dates below were read by the app's rules")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    public var body: some View {
        VStack(spacing: 0) {
            controls
            aiPicture
            Divider()
            if events.isEmpty {
                placeholder
            } else {
                List {
                    let groups = groupedByZoom()
                    let silent = TimelineGaps.gaps(in: events.filter(\.hasTrustworthyDate).map(\.date),
                                                   minimumDays: TimelineGaps.thresholdDays(for: zoom.rawValue))
                    ForEach(Array(groups.enumerated()), id: \.element.0) { index, group in
                        let (header, bucket) = group
                        Section(header) {
                            ForEach(bucket) { event in
                                row(for: event)
                            }
                        }
                        // P3.3 — mark a silent stretch before the next (older) section.
                        if index + 1 < groups.count,
                           let older = groups[index + 1].1.map(\.date).max(),
                           let newerStart = bucket.map(\.date).min(),
                           let gap = silent.first(where: { $0.from >= older && $0.to <= newerStart }) {
                            Label(TimelineGaps.label(gap), systemImage: "ellipsis")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .listRowBackground(Color.clear)
                                .accessibilityLabel(TimelineGaps.label(gap))
                        }
                    }
                    // Unified path TIME-11 (owner 2026-11-22, round 2) — not tested yet.
                    if let order = undatedOrder, !order.placed.isEmpty {
                        let byID = Dictionary(events.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { a, _ in a })
                        Section("Undated events — \(UndatedOrder.Result.label)") {
                            ForEach(order.placed) { p in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(p.rank). \(byID[p.id]?.title ?? p.id)").font(.body)
                                    ForEach(p.reasons, id: \.self) { Text($0).font(.caption).foregroundStyle(.secondary) }
                                }
                                .contentShape(Rectangle())
                                .onTapGesture { if let e = byID[p.id] { detailSheetEvent = e } }
                                .accessibilityElement(children: .combine)
                                .accessibilityAddTraits(.isButton)
                                .accessibilityAction { if let e = byID[p.id] { detailSheetEvent = e } }   // L8
                            }
                            if !order.notPlaced.isEmpty {
                                Text("\(order.notPlaced.count) undated events with no order evidence.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    if showExcluded && !excludedEvents.isEmpty {
                        Section("Excluded — hidden from the timeline & answers, kept for the record") {
                            ForEach(excludedEvents) { event in
                                HStack {
                                    Text(Self.formatDate(event))
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.tertiary)
                                        .frame(width: 130, alignment: .leading)
                                    Text(event.title).font(.body).foregroundStyle(.secondary)
                                    Spacer()
                                    Image(systemName: "arrow.uturn.backward")
                                        .foregroundStyle(Theme.brand)
                                }
                                .opacity(0.7)
                                .contentShape(Rectangle())
                                .onTapGesture { detailSheetEvent = event }
                                .help("Open to restore this event")
                                .accessibilityElement(children: .combine)
                                .accessibilityAddTraits(.isButton)
                                .accessibilityAction { detailSheetEvent = event }   // L8
                            }
                        }
                    }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
            }
        }
        .background(AuroraBackdrop(intensity: 0.5))
        .task { await refresh() }
        .task(id: events.map(\.id)) { await loadVersionCounts() }
        .sheet(item: $versionSheetEvent) { ev in
            EventVersionDiffSheet(event: ev) { versionSheetEvent = nil }
                .environment(appState)
        }
        .sheet(item: $detailSheetEvent) { ev in
            EventDetailSheet(event: ev, onClose: { detailSheetEvent = nil },
                             onReviewChanged: { Task { await refresh() } })
                .environment(appState)
        }
    }

    private var controls: some View {
        VStack(spacing: 8) {
            HStack {
                Picker("Scope", selection: $scopeIndex) {
                    ForEach(0..<scopes.count, id: \.self) { i in
                        Text(scopes[i]).tag(i)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                if scopeIndex >= 2 {
                    TextField("Name", text: $scopeName)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 200)
                }

                Button("Refresh") {
                    Task { await refresh() }
                }
                .guidance(GuidanceTip("Refresh timeline",
                                      what: "Rebuilds the chronology from the latest library — dated events across your whole archive, marked proven vs. inferred. Use it after adding new files."))
            }
            HStack {
                Text("Zoom")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Picker("Zoom", selection: $zoom) {
                    ForEach(ZoomLevel.allCases) { level in
                        Text(level.label).tag(level)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Spacer()
                Text("\(events.count) events")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                if !excludedEvents.isEmpty {
                    Toggle(isOn: $showExcluded) {
                        Label("Excluded (\(excludedEvents.count))", systemImage: "eye.slash")
                    }
                    .toggleStyle(.button)
                    .controlSize(.small)
                }
                Menu {
                    Button("CSV (spreadsheet)") { Task { await export(.csv) } }
                        .accessibilityIdentifier("timeline.export.csv")
                    Button("Markdown") { Task { await export(.markdown) } }
                        .accessibilityIdentifier("timeline.export.markdown")
                } label: {
                    Label("Export", systemImage: "square.and.arrow.up")
                }
                .menuStyle(.button)
                .controlSize(.small)
                .fixedSize()
                .disabled(events.isEmpty)
                .accessibilityIdentifier("timeline.export")
                .help("Export the events shown — this scope, without excluded events — oldest first, with each event's source file and confidence.")
            }
            if let exportStatus {
                Text(exportStatus)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("timeline.export.status")
            }
        }
        .padding()
    }

    private var placeholder: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Theme.brandGradient(0.16))
                    .frame(width: 84, height: 84)
                Image(systemName: "calendar.day.timeline.left")
                    .scaledFont(34, weight: .light, relativeTo: .largeTitle)
                    .foregroundStyle(Theme.brandGradient())
            }
            Text("Your timeline")
                .font(Theme.display(24, .bold))
            Text("Add your files and every dated event in them — payments, letters, filings — lines up here in order, automatically.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            Button {
                SurfaceOpener.open(.sources)
            } label: { Label("Add your files", systemImage: "folder") }
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// T9 — Prepend "~" to dates we don't fully trust (mtime-fallback,
    /// roughly anything below the 0.6 threshold).
    /// Phase J.16 — DatePrecision-aware label. Shows "On Mar 14,
    /// 2025" / "in March 2025" / "during 2025" / "in the 2020s"
    /// instead of pretending every event is day-precise. The `~`
    /// prefix is still added when the *confidence* in the date is
    /// low, independent of precision.
    static func formatDate(_ event: Event) -> String {
        let phrase = event.datePrecision.renderPhrase(date: event.date)
        let trimmed = phrase
            .replacingOccurrences(of: "On ", with: "")
            .replacingOccurrences(of: "in ", with: "")
            .replacingOccurrences(of: "during ", with: "")
            .replacingOccurrences(of: " at ", with: " ")
        return event.dateConfidence < 0.6 ? "~ \(trimmed)" : trimmed
    }

    private func row(for event: Event) -> some View {
        HStack(alignment: .top) {
            Text(Self.formatDate(event))
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .frame(width: 130, alignment: .leading)
                .help(Self.dateTooltip(event))
            VStack(alignment: .leading, spacing: 4) {
                Text(event.title).font(.body)
                if let summary = event.summary {
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                confidenceOverlay(event)
            }
            Spacer()
            if let count = versionCountByEvent[event.id], count >= 2 {
                Button {
                    versionSheetEvent = event
                } label: {
                    Label("\(count)", systemImage: "clock.arrow.circlepath")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.orange)
                }
                .buttonStyle(.plain)
                .help("\(count) versions on file — tap to view the change history.")
            }
            Text(event.kind.rawValue)
                .font(.caption2)
                .foregroundStyle(.tint)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture {
            detailSheetEvent = event
        }
        // L8: the row opens from VoiceOver and the keyboard too (its versions button stays its own control).
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Open event") { detailSheetEvent = event }
    }

    /// Phase J.20 — poll the event_versions table once per refresh
    /// so the row badge can show how many edits each event has
    /// accumulated. Cheap single COUNT-per-event would be N queries;
    /// this batches into one GROUP BY.
    private func loadVersionCounts() async {
        guard let db = appState.database, !events.isEmpty else { return }
        let ids = events.map(\.id)
        let placeholders = ids.map { _ in "?" }.joined(separator: ",")
        let rows = (try? await db.query("""
        SELECT event_id, COUNT(*) FROM event_versions
        WHERE event_id IN (\(placeholders))
        GROUP BY event_id;
        """, ids.map { .uuid($0) })) ?? []
        var counts: [Event.ID: Int] = [:]
        for row in rows {
            guard let id = row.uuid(0), let c = row.int(1) else { continue }
            counts[id] = Int(c)
        }
        await MainActor.run { self.versionCountByEvent = counts }
    }

    /// Phase J.16 — per-event confidence overlay. Two-color bar:
    /// blue half is `confidence` (semantic), purple half is
    /// `dateConfidence` (when the event happened). The tooltip
    /// spells out the precision tier so the user understands why a
    /// 2025-quarter event isn't "exactly March 14."
    @ViewBuilder
    private func confidenceOverlay(_ event: Event) -> some View {
        HStack(spacing: 6) {
            confidenceBar(value: event.confidence.value, tint: .blue, label: "ev")
            confidenceBar(value: event.dateConfidence, tint: .purple, label: "date")
            Text(event.datePrecision.displayName)
                .font(.caption2.monospaced())
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func confidenceBar(value: Double, tint: Color, label: String) -> some View {
        HStack(spacing: 3) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(tint.opacity(0.12))
                        .frame(height: 4)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(tint.opacity(0.7))
                        .frame(width: proxy.size.width * value, height: 4)
                }
            }
            .frame(width: 48, height: 4)
            Text(String(format: "%.0f", value * 100))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }

    static func dateTooltip(_ event: Event) -> String {
        var lines: [String] = []
        lines.append("Precision: \(event.datePrecision.displayName)")
        lines.append(String(format: "Date confidence: %.0f%%", event.dateConfidence * 100))
        lines.append(String(format: "Event confidence: %.0f%%", event.confidence.value * 100))
        if event.dateConfidence < 0.6 {
            lines.append("(Approximate — system flagged low date confidence.)")
        }
        return lines.joined(separator: "\n")
    }

    private func refresh() async {
        guard let engine = appState.timelineEngine else { return }
        loading = true
        let view = currentView()
        let results = (try? await engine.reconstruct(view)) ?? []
        let hidden = (try? await appState.events?.listRejected(limit: 500)) ?? []
        let scope = Self.scopeLabel(view)
        await MainActor.run {
            self.events = results
            self.undatedOrder = Self.undatedOrder(results)   // Unified path TIME-11 (owner 2026-11-22, round 2) — not tested yet.
            self.excludedEvents = hidden
            self.loadedScope = scope
            self.exportStatus = nil
            self.loading = false
        }
    }

    /// Unified path TIME-11 (owner 2026-11-22, round 2) — not tested yet. The archive Timeline's undated events (date
    /// confidence below 0.5) ordered by UndatedOrder against the trustworthy-dated ones; source order = the event's source
    /// document and its position (page, then character offset) in it.
    nonisolated static func undatedOrder(_ events: [Event]) -> UndatedOrder.Result? {
        let undated = events.filter { !$0.hasTrustworthyDate }
        guard !undated.isEmpty else { return nil }
        let items = undated.map { e in
            let pos = e.sourceRange.flatMap { r in r.characterRange.map { $0.lowerBound + (r.pageNumber ?? 0) * 10_000_000 } ?? r.pageNumber.map { $0 * 10_000_000 } }
            return UndatedOrder.Item(id: e.id.uuidString, text: [e.title, e.summary ?? ""].joined(separator: " "),
                                     documentKey: .init(sourceID: e.sourceObjectID, versionRecordedAt: nil, position: pos))
        }
        let anchors = events.filter(\.hasTrustworthyDate).map { UndatedOrder.Anchor(id: $0.id.uuidString, text: [$0.title, $0.summary ?? ""].joined(separator: " "), date: $0.date) }
        return UndatedOrder.order(undated: items, dated: anchors)
    }

    static func scopeLabel(_ view: TimelineEngine.View) -> String {
        switch view {
        case .global: return "Global"
        case .financial: return "Financial"
        case .project(let n): return "Project: \(n)"
        case .person(let n): return "Person: \(n)"
        case .company(let n): return "Company: \(n)"
        }
    }

    /// Export the events on screen (text formats only, so the protected-identity gate can replace names).
    private func export(_ format: LedgerExportFormat) async {
        #if canImport(AppKit)
        let shown = events
        var names: [UUID: String] = [:]
        let ids = Array(Set(shown.map(\.sourceObjectID)))
        if let db = appState.database, !ids.isEmpty {
            do {
                for chunk in stride(from: 0, to: ids.count, by: 500).map({ Array(ids[$0..<min($0 + 500, ids.count)]) }) {
                    let rows = try await db.query("""
                        SELECT ko.id, f.url FROM knowledge_objects ko JOIN files f ON f.id = ko.file_id
                        WHERE ko.id IN (\(chunk.map { _ in "?" }.joined(separator: ",")));
                        """, chunk.map { .uuid($0) })
                    for r in rows {
                        if let id = r.uuid(0), let name = r.string(1).flatMap({ URL(string: $0)?.lastPathComponent }) { names[id] = name }
                    }
                }
            } catch {
                KalsmritikoshLog.ui.error("Timeline export: source names unreadable: \(error.localizedDescription, privacy: .public)")
            }
        }
        let table = TimelineExport.table(events: shown, scope: loadedScope, dateLabel: Self.formatDate, sourceNames: names)
        let text: String
        switch ProtectedExport.prepare(TimelineExport.render(table, format: format)) {
        case .success(let safe): text = safe
        case .failure(let refusal): refusal.present(); return
        }
        let panel = NSSavePanel.makeForSaving()
        if let type = UTType(filenameExtension: format.fileExtension) { panel.allowedContentTypes = [type] }
        panel.nameFieldStringValue = "\(table.title.replacingOccurrences(of: "/", with: "-")).\(format.fileExtension)"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        // Deep dive batch 4: checked again at write — a source protected while the panel was open still stops the file.
        switch await ProtectedExport.writeRechecked(text, to: url, refuseIfPresent: false, names: { try await appState.protectedNamesNow() }) {
        case .success:
            exportStatus = String(localized: "\(table.rows.count) events exported to \(url.lastPathComponent).", bundle: L10n.bundle)
        case .failure(let refusal):
            KalsmritikoshLog.ui.error("Timeline export refused at write")
            exportStatus = refusal.reason
            refusal.present()
        }
        #endif
    }

    private func currentView() -> TimelineEngine.View {
        switch scopeIndex {
        case 1: return .financial
        case 2: return .project(scopeName)
        case 3: return .person(scopeName)
        case 4: return .company(scopeName)
        default: return .global
        }
    }

    private func groupedByMonth() -> [(String, [Event])] {
        groupedByZoom()
    }

    /// Phase J.18 — zoom-aware grouping. Same event list, different
    /// section headers depending on the picker. Day grouping shows
    /// "Mon, Mar 14, 2025", Month "March 2025", Year "2025",
    /// Decade "2020s".
    private func groupedByZoom() -> [(String, [Event])] {
        let fmt = DateFormatter()
        let calendar = Calendar.current
        switch zoom {
        case .day:    fmt.dateFormat = "EEE, MMM d, yyyy"
        case .month:  fmt.dateFormat = "MMMM yyyy"
        case .year:   fmt.dateFormat = "yyyy"
        case .decade: fmt.dateFormat = "yyyy"
        }
        let groups = Dictionary(grouping: events) { event -> String in
            switch zoom {
            case .decade:
                let year = calendar.component(.year, from: event.date)
                let decadeStart = (year / 10) * 10
                return "\(decadeStart)s"
            default:
                return fmt.string(from: event.date)
            }
        }
        return groups.sorted {
            ($0.value.first?.date ?? .distantPast) > ($1.value.first?.date ?? .distantPast)
        }
    }
}

/// Phase J.20 — Vol 25 ¶10 / Vol 17 §A6 SCD2 chain viewer. Reads
/// every version row for an event and renders the chain oldest →
/// newest with per-field diffs against the previous version.
private struct EventVersionDiffSheet: View {
    let event: Event
    let onClose: () -> Void
    @Environment(AppState.self) private var appState
    @State private var versions: [EventVersion] = []
    @State private var loading: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "clock.arrow.circlepath")
                    .foregroundStyle(.orange)
                Text("Event change history")
                    .font(.headline)
                Spacer()
                Button("Close", action: onClose)
                    .keyboardShortcut(.cancelAction)
            }
            Text(event.title)
                .font(.title3.weight(.medium))
                .textSelection(.enabled)
            Divider()
            if loading {
                HStack {
                    ProgressView().controlSize(.small)
                    Text("Loading version chain…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else if versions.isEmpty {
                Text("No version history recorded — this event has only its initial state.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(versions.enumerated()), id: \.element.id) { idx, version in
                            versionCard(idx: idx, version: version,
                                        previous: idx > 0 ? versions[idx - 1] : nil)
                        }
                    }
                }
                .frame(minHeight: 280, maxHeight: 480)
            }
        }
        .padding(20)
        .platformFrame(width: 620)
        .task { await load() }
    }

    @ViewBuilder
    private func versionCard(idx: Int, version: EventVersion, previous: EventVersion?) -> some View {
        let dateFmt: DateFormatter = {
            let f = DateFormatter()
            f.dateFormat = "yyyy-MM-dd HH:mm"
            return f
        }()
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("v\(version.version)")
                    .font(.callout.monospaced().weight(.semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.orange.opacity(0.15), in: .capsule)
                    .foregroundStyle(.orange)
                Text(version.agent)
                    .font(.caption.monospaced())
                Spacer()
                Text(dateFmt.string(from: version.recordedAt))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                if version.validTo == nil {
                    Text("current")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.green)
                }
            }
            if let activity = version.activity {
                Text(activity)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let reason = version.reason {
                Text(reason)
                    .font(.caption.italic())
                    .foregroundStyle(.secondary)
            }
            diffRows(current: version, previous: previous)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.05))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.15), lineWidth: 1))
        .cornerRadius(8)
    }

    @ViewBuilder
    private func diffRows(current: EventVersion, previous: EventVersion?) -> some View {
        let curPayload = current.payload
        let prevPayload = previous?.payload
        VStack(alignment: .leading, spacing: 3) {
            diffRow("title", current: curPayload.title, previous: prevPayload?.title)
            diffRow("kind", current: curPayload.kind.rawValue, previous: prevPayload?.kind.rawValue)
            diffRow("date",
                    current: curPayload.datePrecision.renderPhrase(date: curPayload.date),
                    previous: prevPayload.map { $0.datePrecision.renderPhrase(date: $0.date) })
            diffRow("precision",
                    current: curPayload.datePrecision.displayName,
                    previous: prevPayload?.datePrecision.displayName)
            diffRow("date conf",
                    current: String(format: "%.0f%%", curPayload.dateConfidence * 100),
                    previous: prevPayload.map { String(format: "%.0f%%", $0.dateConfidence * 100) })
            if let summary = curPayload.summary, !summary.isEmpty {
                diffRow("summary", current: summary, previous: prevPayload?.summary, maxLines: 3)
            }
        }
    }

    @ViewBuilder
    private func diffRow(_ label: String, current: String, previous: String?, maxLines: Int = 1) -> some View {
        let changed = previous != nil && previous != current
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(label)
                .font(.caption2.monospaced())
                .foregroundStyle(.secondary)
                .frame(width: 80, alignment: .leading)
            Text(current)
                .font(.caption)
                .lineLimit(maxLines)
                .foregroundStyle(changed ? .primary : .secondary)
                .strikethrough(false)
            if changed, let prev = previous {
                Text("(was \(prev))")
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .lineLimit(maxLines)
            }
        }
    }

    private func load() async {
        guard let repo = appState.eventVersions else {
            await MainActor.run { self.loading = false }
            return
        }
        let list = (try? await repo.versions(of: event.id)) ?? []
        await MainActor.run {
            self.versions = list
            self.loading = false
        }
    }
}

/// P3.3 — silent stretches on the timeline axis. A gap is a run with no
/// trustworthy-dated record longer than the zoom's threshold; drawn between
/// sections so an empty year never looks like the month after the last one.
public enum TimelineGaps {
    public struct Gap: Equatable, Sendable {
        public let from: Date
        public let to: Date
        public var days: Int { Int(to.timeIntervalSince(from) / 86_400) }
    }

    /// Minimum silent days worth marking at a zoom.
    public nonisolated static func thresholdDays(for zoomRaw: String) -> Int {
        switch zoomRaw {
        case "day": return 30
        case "year": return 365
        case "decade": return 1_095
        default: return 90
        }
    }

    /// Gaps between consecutive trustworthy dates longer than `minimumDays`.
    public nonisolated static func gaps(in dates: [Date], minimumDays: Int) -> [Gap] {
        let sorted = dates.sorted()
        guard sorted.count >= 2 else { return [] }
        var out: [Gap] = []
        for (a, b) in zip(sorted, sorted.dropFirst()) where b.timeIntervalSince(a) > Double(minimumDays) * 86_400 {
            out.append(Gap(from: a, to: b))
        }
        return out
    }

    /// "No dated records for 7 months (Feb 2023 – Sep 2023)".
    public nonisolated static func label(_ gap: Gap) -> String {
        let f = DateFormatter()
        f.dateFormat = "MMM yyyy"
        let days = gap.days
        let span: String
        if days >= 730 { span = "\(days / 365) years" }
        else if days >= 60 { span = "\(days / 30) months" }
        else { span = "\(days) days" }
        return "No dated records for \(span) (\(f.string(from: gap.from)) – \(f.string(from: gap.to)))"
    }
}
