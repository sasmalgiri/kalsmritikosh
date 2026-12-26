//
//  LiveDashboardView.swift
//  Kalsmritikosh
//
//  Phase J.13 — live observability. A single SwiftUI surface that
//  shows the running state of the system: the ingest workflow as a
//  swim-lane, file-area coverage, in-flight ingest, background
//  services, performance counters, and a small entity-graph viz.
//
//  Persona walk 2026-12-07: this is the technical view. Evidence ▸ Reading progress (ReadingProgressView) is the everyday
//  tab and opens this one from its "Technical details…" button; nothing here was removed.
//
//  Renders from `appState.liveMetrics` which is an @Observable
//  polling ~every 2 seconds. No additional polling here — the view
//  redraws when SwiftUI tracks a change in `current`.
//

import SwiftUI
import Charts

public struct LiveDashboardView: View {
    @Environment(AppState.self) private var appState
    @State private var rootCoverage: [(displayName: String, fileCount: Int)] = []
    @State private var tierCounts: [EnrichmentTier: Int] = [:]
    @State private var gapCount: Int = 0
    // U-3.3 — the Health & Self-check panel, replacing the ad-hoc numbers.
    @State private var healthReport: HealthReport?
    @State private var healthRunning = false
    @State private var topicScore: TopicScoreboard?

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if !appState.activeProcesses.isEmpty {
                    activeTasksPanel
                }
                if let live = appState.liveMetrics {
                    snapshotRow(live.current)
                    // U-3.3 — Health & self-check first: invariants a glance,
                    // then the detail panels below.
                    if let report = healthReport {
                        HealthPanelView(report: report, isRunning: healthRunning,
                                        onRunSelfCheck: { Task { await runSelfCheck() } })
                            .cardSurface(cornerRadius: 12)
                        Divider().padding(.vertical, 4)
                    }
                    llmBudgetPanel(live.current)
                    extractionPanel(live)   // Unified path IN-27 (owner 2026-11-22, round 2) — not tested yet.
                    if let score = topicScore, score.total > 0 {
                        topicScoreboardPanel(score)
                    }
                    enrichmentTiersPanel()
                    pipelineStrip(live.current.pipelineCounters)
                    throughputChart(live.throughput)
                    Divider().padding(.vertical, 4)
                    HStack(alignment: .top, spacing: 18) {
                        fileAreasPanel
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                        formatBreakdownPanel(live.formatCounts)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                    Divider().padding(.vertical, 4)
                    coveragePanel(live.current)
                    Divider().padding(.vertical, 4)
                    HStack(alignment: .top, spacing: 18) {
                        servicesPanel(live.serviceStatuses)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                        performancePanel(live.current)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                } else {
                    ContentUnavailableView(
                        "Live metrics not booted yet",
                        systemImage: "waveform.path.ecg",
                        description: Text("Wait for AppState to finish booting; the live polling task starts as the final boot step.")
                    )
                }
                Spacer(minLength: 24)
            }
            .padding(18)
        }
        .task {
            await loadRootCoverage()
        }
        .task {
            await loadEnrichmentTiers()
        }
        // REBUILD WHEN THE SAMPLE MOVES. A plain `.task` runs once at
        // view-appear and loses the race against `liveMetrics.start()` in
        // `.onAppear`, so the panel captured an empty sample and then showed
        // "chunks: 0" beside a card reading 9,611 for the rest of the session.
        // Keying the task on the sample's capture time rebuilds it each tick,
        // which is cheap: the coverage rows are struct reads and the two
        // invariant queries are indexed counts.
        .task(id: appState.liveMetrics?.current.capturedAt) {
            healthReport = await HealthReportBuilder.build(appState: appState)
        }
        .task {
            topicScore = await appState.topicScoreboard()
        }
        .onAppear {
            // Phase J.13 — start polling only while the Live tab is
            // visible. Saves ~0.5–1% continuous CPU when the user is
            // on Ask / History / Notebook / etc.
            appState.liveMetrics?.start()
        }
        .onDisappear {
            appState.liveMetrics?.stop()
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Image(systemName: "waveform.path.ecg")
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text("Technical details")
                        .font(.title2.weight(.semibold))
                    InfoPopoverButton(
                        title: "Technical details",
                        message: "The reading engine's own counters while you work — for support, or if something looks wrong. Evidence ▸ Reading progress says the same in everyday words: what was read, what is still being read and what could not be read.",
                        systemImage: "waveform.path.ecg",
                        bullets: [
                            "Pipeline stages + throughput (files/sec)",
                            "Reading depth (hot/warm/cold) and detected gaps",
                            "Provider health, cache hit-rate, LLM call counts"  // jargon-ok: developer diagnostics
                        ]
                    )
                }
                Text("The reading engine in real time — stages, throughput, reading depth, gaps, service health and the internal checks.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let last = appState.liveMetrics?.current.capturedAt,
               last > .distantPast {
                Text("updated \(last.formatted(date: .omitted, time: .standard))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Active tasks (every long-running job: start, elapsed, ETA)

    private var activeTasksPanel: some View {
        // Recomputed each ~2s poll (liveMetrics.current changes drive a redraw),
        // so elapsed/ETA stay live without a separate timer here.
        let now = Date()
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "gearshape.2")
                    .foregroundStyle(Theme.brand)
                    .symbolEffect(.pulse)
                Text("Active tasks")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(appState.activeProcesses.count) running")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            ForEach(appState.activeProcesses) { a in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(a.title).font(.callout.weight(.medium))
                        Spacer()
                        Text(a.statusLine(now: now))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 8) {
                        Text("started \(a.startedAt.formatted(date: .omitted, time: .standard))")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                        Spacer()
                        Text("elapsed \(ProcessActivity.mmss(a.elapsed(now: now)))")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.tertiary)
                    }
                    if let frac = a.fraction {
                        ProgressView(value: frac)
                            .progressViewStyle(.linear)
                            .tint(Theme.brand)
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(cornerRadius: 12, tint: Theme.brand)
    }

    // MARK: - Snapshot

    @ViewBuilder
    private func snapshotRow(_ sample: LiveMetrics.Sample) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 6), spacing: 12) {
            snapshotCell("Files", sample.fileCount, "doc.on.doc")
            snapshotCell("Objects", sample.objectCount, "shippingbox")
            snapshotCell("Chunks", sample.chunkCount, "rectangle.split.3x1")
            snapshotCell("Entities", sample.entityCount, "person.2")
            snapshotCell("Events", sample.eventCount, "calendar.badge.clock")
            snapshotCell("Causal links", sample.causalLinkCount, "arrow.triangle.branch", tint: .purple)
            snapshotCell("Counterfactuals", sample.hypotheticalLinkCount, "questionmark.bubble", tint: .indigo)
            snapshotCell("Memories", sample.memoryCount, "brain.head.profile")
            snapshotCell("Summaries", sample.summaryCount, "text.book.closed")
            snapshotCell("Investigations", sample.investigationCount, "magnifyingglass.circle")
            snapshotCell("Saved Q", sample.savedQueryCount, "bookmark")
            snapshotCell(
                "In flight",
                sample.ingestActiveCount,
                "tray.full",
                tint: sample.ingestActiveCount > 0 ? .green : .secondary
            )
        }
    }

    @ViewBuilder
    private func snapshotCell(_ label: String, _ value: Int, _ icon: String, tint: Color = .tint) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .scaledFont(12, weight: .semibold, relativeTo: .caption)
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(
                        LinearGradient(colors: [tint, tint.opacity(0.7)],
                                       startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: 6)
                    )
                Text(label)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            CountUpText(value) { $0.formatted() }
                .font(.title2.weight(.bold))
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(cornerRadius: 12, tint: tint)
    }

    // MARK: - Apple Intelligence status

    /// Live on-device-AI status, read straight from the FoundationModels
    /// availability API. nil hint = ready; otherwise the exact reason (Apple
    /// Intelligence off, device not eligible, model still preparing). Answers to
    /// plain factual LOOKUPS may still say "no model consulted" — that is the
    /// minimum-LLM design (the deterministic layers answered), not this being off.
    @ViewBuilder
    private var appleIntelligenceStatusChip: some View {
        let hint = FoundationModelsProvider.unavailabilityHint()
        let ready = (hint == nil)
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: ready ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(ready ? .green : .orange)
                .font(.caption2)
            Text(ready
                 ? "Apple Intelligence: on-device model ready"
                 : (hint ?? "Apple Intelligence unavailable"))
                .font(.caption2)
                .foregroundStyle(ready ? .green : .orange)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background((ready ? Color.green : Color.orange).opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    // MARK: - Topic scoreboard (M4 — did AI improve the topic layer?)

    @ViewBuilder
    private func topicScoreboardPanel(_ s: TopicScoreboard) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "square.stack.3d.up.badge.a")
                    .foregroundStyle(Theme.brand)
                Text("Topic quality").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Text("\(Int(s.subjectShapedFraction * 100))% real-subject")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(s.subjectShapedFraction >= 0.7 ? .green : .orange)
            }
            HStack(spacing: 10) {
                budgetTile("Topics", s.total, "square.stack.3d.up", .blue)
                budgetTile("Real subject", s.subjectShaped, "person.crop.circle", .green)
                budgetTile("Document-shaped", s.documentShaped, "doc", .orange)
                budgetTile("AI-polished", s.aiPolished, "sparkles", .purple)
            }
            Text("Fewer document-shaped topics + more AI-polished = AI subject resolution and prose working. Build topics in Settings → Your data to refresh.")
                .font(.caption2).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(cornerRadius: 12)
    }

    // MARK: - LLM budget (ledger-first reduction)

    @ViewBuilder
    private func llmBudgetPanel(_ sample: LiveMetrics.Sample) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "bolt.badge.clock")
                    .foregroundStyle(Theme.brand)
                Text("LLM budget")  // jargon-ok: developer diagnostics
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(Int(sample.llmSkipRate * 100))% skipped")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.green)
            }
            appleIntelligenceStatusChip
            HStack(spacing: 10) {
                budgetTile("Calls run", sample.llmCallsRun, "waveform", .blue)
                budgetTile("Skipped", sample.llmCallsSkipped, "bolt.slash", .green)
                budgetTile("Timeouts", sample.llmTimeouts, "clock.badge.exclamationmark", .orange)
                budgetTile("Embed cache", Int(sample.embedHitRate * 100), "externaldrive.badge.checkmark", .purple, suffix: "%")
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(cornerRadius: 12)
    }

    // MARK: - Extraction telemetry (C-5)

    /// Unified path IN-27 (owner 2026-11-22, round 2) — not tested yet. What the reading rules found since
    /// launch, and the fields where many subjects hold more than one value (a likely rule defect).
    @ViewBuilder
    private func extractionPanel(_ live: LiveMetrics) -> some View {
        let t = live.extraction
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "text.viewfinder").foregroundStyle(Theme.brand)
                Text("Facts found (since launch)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            HStack(spacing: 10) {
                budgetTile("Documents read", t.documents, "doc.text", .blue)
                budgetTile("No facts found", t.documentsWithNoFacts, "doc.questionmark", .orange)
                budgetTile("Unlabelled values set aside", t.strictRejected, "line.3.horizontal.decrease", .purple)
                budgetTile("Empty values dropped", t.emptyValuesDropped, "xmark.circle", .gray)
            }
            if !t.factsByClass.isEmpty {
                Text(t.factsByClass.sorted { $0.value > $1.value }.prefix(6)
                        .map { "\($0.key): \($0.value)" }.joined(separator: " · "))
                    .font(.caption2).foregroundStyle(.secondary)
            }
            if !live.conflictFields.isEmpty {
                Text("Fields where over \(20)% of subjects have more than one value (check the reading rule):")
                    .font(.caption2.weight(.semibold)).foregroundStyle(.orange)
                ForEach(live.conflictFields) { c in
                    Text("\(c.field): \(c.conflicting) of \(c.subjects) subjects (\(Int(c.rate * 100))%)")
                        .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(cornerRadius: 12)
    }

    @ViewBuilder
    private func budgetTile(_ label: String, _ value: Int, _ icon: String, _ tint: Color, suffix: String = "") -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: icon).foregroundStyle(tint).imageScale(.small)
                Text(label).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            HStack(spacing: 0) {
                CountUpText(value).font(.title3.weight(.bold)).monospacedDigit()
                if !suffix.isEmpty { Text(suffix).font(.callout.weight(.semibold)).foregroundStyle(.secondary) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Enrichment tiers (Hot / Warm / Cold)

    @ViewBuilder
    private func enrichmentTiersPanel() -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "thermometer.medium")
                    .foregroundStyle(Theme.brand)
                Text("Reading depth (Hot / Warm / Cold)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            HStack(spacing: 10) {
                tierTile(EnrichmentTier.hot.displayName, tierCounts[.hot] ?? 0, "flame", Theme.brand)
                tierTile(EnrichmentTier.warm.displayName, tierCounts[.warm] ?? 0, "sun.max", .orange)
                tierTile(EnrichmentTier.cold.displayName, tierCounts[.cold] ?? 0, "snowflake", .secondary)
                tierTile("Gaps flagged", gapCount, "questionmark.diamond", .pink)
            }
            Text("Only hot documents get a deep AI reading in Hot/Warm/Cold mode.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(cornerRadius: 12)
    }

    @ViewBuilder
    private func tierTile(_ label: String, _ value: Int, _ icon: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: icon).foregroundStyle(tint).imageScale(.small)
                Text(label).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            CountUpText(value).font(.title3.weight(.bold)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Pipeline swim-lane

    @ViewBuilder
    private func pipelineStrip(_ counters: [PipelineMetrics.Stage: Int]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Reading workflow")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            HStack(spacing: 0) {
                ForEach(Array(PipelineMetrics.Stage.allCases.enumerated()), id: \.element) { idx, stage in
                    let count = counters[stage] ?? 0
                    VStack(spacing: 2) {
                        Text(stage.humanLabel)
                            .font(.caption2.weight(.semibold))
                        Text(count.formatted())
                            .font(.callout.monospacedDigit())
                    }
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(
                        Self.stageColor(for: stage).opacity(0.15),
                        in: .rect(cornerRadius: 6)
                    )
                    if idx < PipelineMetrics.Stage.allCases.count - 1 {
                        Image(systemName: "chevron.right")
                            .imageScale(.small)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 2)
                    }
                }
            }
            if let lastFile = appState.liveMetrics?.current.ingestLastFile {
                Text("last file: \(lastFile)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private static func stageColor(for stage: PipelineMetrics.Stage) -> Color {
        switch stage {
        case .discovered:    return .blue
        case .parse:         return .cyan
        case .loaded:        return .teal
        case .chunked:       return .green
        case .embedded:      return .mint
        case .entities:      return .orange
        case .events:        return .pink
        case .relationships: return .purple
        case .bonds:         return .indigo
        }
    }

    // MARK: - Throughput chart

    @ViewBuilder
    private func throughputChart(_ points: [LiveMetrics.ThroughputPoint]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Throughput (last \(points.count) samples)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            if points.isEmpty {
                Text("warming up…")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                Chart {
                    ForEach(points) { point in
                        ForEach(PipelineMetrics.Stage.allCases, id: \.self) { stage in
                            LineMark(
                                x: .value("Time", point.timestamp),
                                y: .value(stage.humanLabel, point.perStage[stage] ?? 0)
                            )
                            .foregroundStyle(by: .value("Stage", stage.humanLabel))
                            .interpolationMethod(.monotone)
                        }
                    }
                }
                .frame(height: 120)
                .chartXAxis(.hidden)
                .chartLegend(position: .bottom, alignment: .leading)
            }
        }
    }

    // MARK: - File areas

    private var fileAreasPanel: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("File areas")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            if rootCoverage.isEmpty {
                Text("No folders added yet — add one in Sources.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(rootCoverage, id: \.displayName) { row in
                    HStack {
                        Image(systemName: "folder")
                            .foregroundStyle(.tint)
                        Text(row.displayName)
                            .font(.callout)
                            .lineLimit(1)
                        Spacer()
                        Text("\(row.fileCount) files")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(12)
        .background(Color.secondary.opacity(0.04))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
        )
        .cornerRadius(10)
    }

    // MARK: - Background services

    private func servicesPanel(_ statuses: [LastRunStatus]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Background services")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ForEach(statuses, id: \.serviceID) { status in
                richServicePill(status: status)
            }
            // Health pills for the services that don't yet expose
            // LastRunStatus (status will be added incrementally).
            simplePill(label: "NarrativeSlotBackfiller")
            simplePill(label: "QualityTierBackfiller")
            simplePill(label: "ContextPrefixBackfiller")
            simplePill(label: "NightlyCompressionScheduler")
            simplePill(label: "FolderWatcher",
                       reachable: appState.folderWatcher != nil)
            simplePill(label: "IncrementalUpdater",
                       reachable: appState.incrementalUpdater != nil)
        }
        .padding(12)
        .background(Color.secondary.opacity(0.04))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
        )
        .cornerRadius(10)
    }

    @ViewBuilder
    private func richServicePill(status: LastRunStatus) -> some View {
        let pretty = Self.prettyServiceID(status.serviceID)
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Circle()
                    .fill(status.idle ? .green : .yellow)
                    .frame(width: 8, height: 8)
                Text(pretty)
                    .font(.caption.monospaced())
                Spacer()
                Text(status.idle ? "idle" : "running")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            if let finishedAt = status.finishedAt {
                HStack(spacing: 6) {
                    Text("last run \(Self.relativeAgo(finishedAt))")
                    Text("· \(status.resultCount) results")
                    if let dur = status.durationSeconds {
                        Text(String(format: "· %.1fs", dur))
                    }
                    Text("· runs total: \(status.runCount)")
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            } else {
                Text("not yet run")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func simplePill(label: String, reachable: Bool = true) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(reachable ? .green : .red)
                .frame(width: 8, height: 8)
            Text(label)
                .font(.caption.monospaced())
            Spacer()
            Text(reachable ? "running" : "off")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private static func prettyServiceID(_ id: String) -> String {
        switch id {
        case "kalsmritikosh.causal.discover":       return "CausalDiscoverer"
        case "kalsmritikosh.cooccurrence.builder":  return "CooccurrenceGraphBuilder"
        case "kalsmritikosh.community.detect":      return "AgglomerativeCommunityDetector"
        case "kalsmritikosh.community.summarize":   return "CommunitySummarizer"
        default:                            return id
        }
    }

    private static func relativeAgo(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    // MARK: - Format breakdown

    private func formatBreakdownPanel(_ counts: [LiveMetrics.FormatCount]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Files by format")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            if counts.isEmpty {
                Text("No files read yet — add a folder in Sources.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                let maxCount = max(1, counts.map(\.count).max() ?? 1)
                ForEach(counts) { row in
                    HStack(alignment: .center, spacing: 8) {
                        Text(row.id.uppercased())
                            .font(.caption2.monospaced())
                            .frame(width: 56, alignment: .leading)
                        GeometryReader { proxy in
                            let frac = Double(row.count) / Double(maxCount)
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color.accentColor.opacity(0.6))
                                .frame(width: proxy.size.width * frac, height: 12)
                        }
                        .frame(height: 12)
                        Text("\(row.count)")
                            .font(.caption2.monospacedDigit())
                            .frame(width: 56, alignment: .trailing)
                    }
                }
            }
        }
        .padding(12)
        .background(Color.secondary.opacity(0.04))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
        )
        .cornerRadius(10)
    }

    // MARK: - Performance

    @ViewBuilder
    private func performancePanel(_ sample: LiveMetrics.Sample) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Performance")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            perfRow("DB on disk", value: Self.formatBytes(sample.dbBytes))
            perfRow("Process RAM", value: Self.formatBytes(Int64(sample.processMemoryBytes)))
            if let hardware = appState.hardware {
                perfRow("Device RAM", value: Self.formatBytes(Int64(hardware.totalRAMBytes)))
                perfRow("CPU cores", value: "\(ProcessInfo.processInfo.activeProcessorCount)")
            }
            if appState.hnswIndex != nil {
                perfRow("HNSW index", value: "ready")
            }
            perfRow("Memory cache", value: "warmed: \(appState.memoryCache != nil ? "✓" : "—")")
            perfRow("Bond graph cache", value: "warmed: \(appState.bondGraphCache != nil ? "✓" : "—")")
        }
        .padding(12)
        .background(Color.secondary.opacity(0.04))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
        )
        .cornerRadius(10)
    }

    @ViewBuilder
    private func perfRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.caption.monospacedDigit())
        }
    }

    // MARK: - Coverage progress bars

    /// Dynamic % progress for the actual pipeline stages. Each row
    /// shows the live ratio of "rows produced so far" to "candidates"
    /// (typically files or KOs depending on the stage), animated on
    /// every poll so the user sees progress in real time.
    @ViewBuilder
    private func coveragePanel(_ sample: LiveMetrics.Sample) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Pipeline coverage")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            // 1. Files → KOs (extraction coverage)
            progressRow(
                label: "Files → KnowledgeObjects",  // jargon-ok: developer diagnostics: pipeline stage names
                numerator: sample.objectCount,
                denominator: sample.fileCount,
                tint: .blue
            )
            // 2. Chunks → embeddings
            progressRow(
                label: "Chunks → Vectors",  // jargon-ok: developer diagnostics: pipeline stage names
                numerator: sample.vectorCount,
                denominator: sample.chunkCount,
                tint: .teal
            )
            // Fix PERF-28 (owner 2026-11-23): a degraded or retrying embedder is said, never hidden.
            if let line = sample.embeddingHealthLine {
                Label(line, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("embeddingHealthLine")
            }
            // 3. KOs → at least one entity (proxy: entityCount /
            //    objectCount, capped at 100% since a single KO may
            //    contribute many entities).
            progressRow(
                label: "KOs → Entities",  // jargon-ok: developer diagnostics: pipeline stage names
                numerator: min(sample.entityCount, sample.objectCount),
                denominator: sample.objectCount,
                tint: .orange
            )
            // 4. KOs → at least one event.
            progressRow(
                label: "KOs → Events",  // jargon-ok: developer diagnostics: pipeline stage names
                numerator: min(sample.eventCount, sample.objectCount),
                denominator: sample.objectCount,
                tint: .pink
            )
            // 5. Events → causal density (links per 2 events, capped).
            progressRow(
                label: "Events → Causal links",
                numerator: sample.causalLinkCount,
                denominator: max(1, sample.eventCount / 2),
                tint: .purple
            )
            // 6. In-flight indicator (just an indeterminate-feeling
            //    bar based on current activity).
            if sample.ingestActiveCount > 0 {
                HStack(spacing: 8) {
                    Image(systemName: "tray.full.fill")
                        .foregroundStyle(.green)
                    Text("\(sample.ingestActiveCount) files in flight")
                        .font(.caption.monospacedDigit())
                    if let last = sample.ingestLastFile {
                        Text("· last: \(last)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.04))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
        )
        .cornerRadius(10)
    }

    @ViewBuilder
    private func progressRow(
        label: String,
        numerator: Int,
        denominator: Int,
        tint: Color
    ) -> some View {
        let ratio: Double = denominator <= 0
            ? 0
            : min(1.0, Double(numerator) / Double(denominator))
        let pct = Int((ratio * 100).rounded())
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                    .font(.caption)
                Spacer()
                Text("\(numerator.formatted()) / \(denominator.formatted())  ·  \(pct)%")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.secondary.opacity(0.15))
                        .frame(height: 8)
                    RoundedRectangle(cornerRadius: 3)
                        .fill(tint.opacity(0.85))
                        .frame(width: proxy.size.width * ratio, height: 8)
                        .animation(.easeInOut(duration: 0.6), value: ratio)
                }
            }
            .frame(height: 8)
        }
    }

    // MARK: - I/O

    /// U-3.3 — re-gather the health report on demand ("Run self-check").
    private func runSelfCheck() async {
        healthRunning = true
        healthReport = await HealthReportBuilder.build(appState: appState)
        healthRunning = false
    }

    private func loadRootCoverage() async {
        var rows: [(String, Int)] = []
        for root in appState.bookmarks.roots {
            let count = await appState.countFiles(underRoot: root)
            rows.append((root.displayName, count))
        }
        await MainActor.run { self.rootCoverage = rows }
    }

    private func loadEnrichmentTiers() async {
        let counts = await appState.enrichment?.countsByTier() ?? [:]
        let gaps = await appState.gapNodes?.count() ?? 0
        await MainActor.run {
            self.tierCounts = counts
            self.gapCount = gaps
        }
    }

    private static func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useGB, .useKB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}

private extension Color {
    static var tint: Color { Color.accentColor }
}
