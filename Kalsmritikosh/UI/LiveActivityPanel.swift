//
//  LiveActivityPanel.swift
//  Kalsmritikosh
//
//  The little "what's happening" window pinned to the sidebar corner. Shows a
//  plain-language status line, a progress bar, the granular pipeline stages
//  (Parse → Chunk → Embed → Entities → Events → Links — so the token/embedding
//  path is visible, not just "reading"), and Pause / Resume / Stop controls
//  while a bulk ingest is running. Tap the card for the full Live dashboard.
//

import SwiftUI

struct LiveActivityPanel: View {
    @Environment(AppState.self) private var appState
    /// Jump to the full Live dashboard for detail.
    let onOpen: () -> Void

    /// Live parse/embed progress, refreshed on a light ~2s poll while the panel
    /// is on screen (it always is — it lives in the sidebar).
    @State private var progress = AppState.IngestProgress()
    /// Per-stage cumulative counters (Parse/Chunk/Embed/Entities/Events/…) so the
    /// user can watch EVERY ingest path advance, including the embedding path.
    @State private var stages: [PipelineMetrics.Stage: Int] = [:]
    /// Ticked on each poll so elapsed/ETA on active processes stay live.
    @State private var now = Date()

    private enum Stage { case reading, search, organizing, tidying, ready }

    private var stage: Stage {
        if appState.ingestActiveCount > 0 || progress.parsing { return .reading }
        if progress.embedding { return .search }
        if appState.isDistillingMemory { return .organizing }
        if appState.maintenanceActive { return .tidying }
        return .ready
    }

    private var busy: Bool { stage != .ready }

    /// Pause/Resume/Stop only make sense for a bulk pass (the only cancellable
    /// unit); single-file watcher/boost ingests leave `ingestRunState == .idle`.
    private var showControls: Bool { appState.ingestRunState != .idle }

    private var title: String {
        if appState.ingestRunState == .paused { return "Paused" }
        switch stage {
        case .reading:    return "Reading your files…"
        case .search:     return "Getting search ready…"
        case .organizing: return "Organizing…"
        case .tidying:    return "Tidying up…"
        case .ready:      return "Ready"
        }
    }

    var body: some View {
        VStack(spacing: 6) {
            Button(action: onOpen) { card }
                .buttonStyle(.plain)
                .help("What the app is doing — tap for details")
            if showControls { controls }
            // W5 (owner 2026-12-18): the last import's receipt, read from the durable run record — it does not disappear
            // when the stage above changes, and stays until dismissed.
            ImportReceiptCard()
            if let sug = appState.pendingModelSuggestion { modelBanner(sug) }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 10)
        .animation(.easeInOut(duration: 0.25), value: busy)
        .animation(.easeInOut(duration: 0.2), value: appState.ingestRunState)
        .task {
            while !Task.isCancelled {
                progress = await appState.ingestProgress()
                stages = await appState.pipelineMetrics?.snapshot() ?? [:]
                now = Date()
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    // MARK: - Card

    private var card: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle()
                    .fill(appState.ingestRunState == .paused ? Color.orange : (busy ? Theme.brand : Color.green))
                    .frame(width: 8, height: 8)
                    .symbolEffect(.pulse, isActive: busy && appState.ingestRunState != .paused)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .scaledFont(9, weight: .semibold, relativeTo: .caption)
                    .foregroundStyle(.tertiary)
            }
            if stage == .reading, progress.filesTotal > 0 {
                bar(progress.filesDone, progress.filesTotal)
                let remaining = max(0, progress.filesTotal - progress.filesDone)
                if remaining > 0 {
                    Text("\(remaining) items remaining")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                if let current = appState.ingestCurrentFile {
                    HStack(spacing: 4) {
                        Image(systemName: "doc.text.magnifyingglass")
                            .scaledFont(8, relativeTo: .caption)
                            .foregroundStyle(Theme.brand)
                        Text("now: \(current)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
            } else if stage == .search, progress.embedTotal > 0 {
                bar(progress.embedDone, progress.embedTotal)
            }
            // Granular pipeline stages — visible during ingest / embedding so the
            // user sees WHICH path is advancing (including the embedding path).
            if stage == .reading || stage == .search {
                stageGrid
            }
            if !appState.activeProcesses.isEmpty {
                Divider().padding(.top, 2)
                ForEach(appState.activeProcesses) { activityRow($0) }
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke((busy ? Theme.brand : Color.secondary).opacity(0.22), lineWidth: 1)
        )
        .contentShape(Rectangle())
    }

    // MARK: - Pipeline stage chips

    /// The full ingest path, in order. `.embedded` is the token/vector path the
    /// user specifically wanted surfaced.
    private static let stageOrder: [PipelineMetrics.Stage] =
        [.parse, .chunked, .embedded, .entities, .events, .relationships]

    /// GUI walk 2026-12-08: everyday words in the sidebar (it showed "Parse · Chunk · Embed · Entities"); the engine's own
    /// names stay in Evidence ▸ Reading progress ▸ Technical details.
    private func shortLabel(_ s: PipelineMetrics.Stage) -> String {
        switch s {
        case .parse:         return "Opened"
        case .chunked:       return "Passages"
        case .embedded:      return "Searchable"
        case .entities:      return "Names"
        case .events:        return "Dates"
        case .relationships: return "Links"
        default:             return s.rawValue.capitalized
        }
    }

    private var stageGrid: some View {
        let cols = [GridItem(.flexible(), spacing: 4),
                    GridItem(.flexible(), spacing: 4),
                    GridItem(.flexible(), spacing: 4)]
        return LazyVGrid(columns: cols, alignment: .leading, spacing: 3) {
            ForEach(Self.stageOrder, id: \.self) { s in
                let n = stages[s] ?? 0
                HStack(spacing: 3) {
                    Text(shortLabel(s))
                        .foregroundStyle(.secondary)
                    Text("\(n)")
                        .foregroundStyle(n > 0 ? Theme.brand : .secondary)
                        .monospacedDigit()
                }
                .font(.caption2.weight(.medium))
                .frame(maxWidth: .infinity, alignment: .leading)
                .opacity(n > 0 ? 1 : 0.4)
            }
        }
        .padding(.top, 1)
    }

    // MARK: - Controls

    private var controls: some View {
        HStack(spacing: 8) {
            if appState.ingestRunState == .paused {
                ctlButton("Resume", "play.fill", tint: Theme.brand) { appState.resumeIngest() }
            } else {
                ctlButton("Pause", "pause.fill", tint: Theme.brand) { appState.pauseIngest() }
            }
            ctlButton("Stop", "stop.fill", tint: .red) { appState.stopIngest() }
            Spacer(minLength: 0)
            if appState.ingestRunState == .stopping {
                Text("Stopping…")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4)
        .disabled(appState.ingestRunState == .stopping)
    }

    // MARK: - Device-suitable model consent prompt

    @ViewBuilder
    private func modelBanner(_ sug: OllamaSetupAdvisor.ModelSuggestion) -> some View {
        let diskGB = String(format: "%.1f GB", Double(sug.approxDiskBytes) / 1_073_741_824)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .scaledFont(10, relativeTo: .caption).foregroundStyle(.orange)
                Text("Model too heavy for this Mac")
                    .font(.caption2.weight(.bold)).foregroundStyle(.primary)
            }
            Text("Install **\(sug.displayName)** (\(diskGB)) — a better fit that answers much faster. Your current model keeps working until then.")
                .font(.caption2).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let p = appState.modelInstallProgress {
                ProgressView(value: p).progressViewStyle(.linear).tint(Theme.brand)
                Text("Downloading… \(Int(p * 100))%").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
            } else {
                HStack(spacing: 8) {
                    Button { Task { await appState.installRecommendedModel() } } label: {
                        Text("Install").font(.caption2.weight(.semibold))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Theme.brand.opacity(0.16), in: Capsule()).foregroundStyle(Theme.brand)
                    }.buttonStyle(.plain)
                    Button { appState.dismissModelSuggestion() } label: {
                        Text("Not now").font(.caption2).foregroundStyle(.secondary)
                    }.buttonStyle(.plain)
                }
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.orange.opacity(0.3), lineWidth: 1))
    }

    private func ctlButton(_ label: String, _ icon: String, tint: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(label, systemImage: icon)
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(tint.opacity(0.14), in: Capsule())
                .foregroundStyle(tint)
        }
        .buttonStyle(.plain)
    }

    /// One named background task: title, live status line, and a bar when the
    /// work is measurable.
    private func activityRow(_ a: ProcessActivity) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "gearshape.2")
                    .scaledFont(9, relativeTo: .caption)
                    .foregroundStyle(Theme.brand)
                    .symbolEffect(.pulse)
                Text(a.title)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text(a.statusLine(now: now))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            if let frac = a.fraction {
                ProgressView(value: frac)
                    .progressViewStyle(.linear)
                    .tint(Theme.brand)
            }
        }
        // Deep-dive fix (2026-12-02): VoiceOver reads one row as one item — what runs and how far.
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("\(a.title), \(a.statusLine(now: now))"))
    }

    /// A simple bar with a trailing "done/total · %" so the count is honest and
    /// legible (not just a bare percentage that can read 100% mid-scan).
    private func bar(_ done: Int, _ total: Int) -> some View {
        let frac = total > 0 ? min(1.0, Double(done) / Double(total)) : 0
        return HStack(spacing: 8) {
            ProgressView(value: frac)
                .progressViewStyle(.linear)
                .tint(Theme.brand)
            Text("\(done)/\(total) · \(Int(frac * 100))%")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
                .fixedSize()
        }
    }
}
