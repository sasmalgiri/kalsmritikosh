//
//  ReadingProgressView.swift
//  Kalsmritikosh
//
//  Persona walk 2026-12-07: the owner found the engine dashboard (chunks, causal links, counterfactuals, LLM budget, a red
//  self-check) sitting as an everyday Evidence tab. No investigator, lawyer, accountant, journalist, researcher, genealogist
//  or person with their own matter works in those words. This tab says, in theirs, how many of their documents were read,
//  how many are still being read and how many could not be read, with the one next step. The engine dashboard is unchanged
//  and opens from "Technical details…"; an internal check that failed is at most one calm line here.
//

import SwiftUI

struct ReadingProgressView: View {
    @Environment(AppState.self) private var appState
    let onNavigate: (Destination) -> Void
    @State private var progress: AppState.IngestProgress?
    @State private var maintenance = false
    @State private var showTechnical = false

    private var words: EvidenceWords { EvidenceWords.current() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                statusCard
                backgroundLine
                if maintenance { maintenanceRow }
                technicalRow
            }
            .padding(20)
            .frame(maxWidth: 820, alignment: .leading)
        }
        .task { await pollProgress() }
        .task { await checkMaintenance() }
        .sheet(isPresented: $showTechnical, onDismiss: { Task { await checkMaintenance() } }) { technicalSheet }
        .accessibilityIdentifier("evidence.readingProgress")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Reading progress").font(Theme.display(28, .bold))
                .accessibilityAddTraits(.isHeader)
            Text("How far the app has got reading your \(words.items).")
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    // MARK: - Read / still reading / could not be read

    private var summary: ReadingProgressSummary? {
        guard let p = progress else { return nil }
        return ReadingProgressSummary.make(read: max(0, p.filesDone - p.filesFailed), reading: max(0, p.filesTotal - p.filesDone),
                                           unread: p.filesFailed, preparing: p.embedding, words: words)
    }

    @ViewBuilder
    private var statusCard: some View {
        if let p = progress, let s = summary {
            VStack(alignment: .leading, spacing: 12) {
                Text(s.headline).font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                countsRow(p)
                if p.parsing {
                    ProgressView(value: Double(p.filesDone), total: Double(max(1, p.filesTotal))).tint(Theme.brand)
                        .accessibilityLabel("Reading")
                        .accessibilityValue("\(p.filesDone.formatted()) of \(p.filesTotal.formatted())")
                }
                Text(s.detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button(s.nextLabel) { go(s.next) }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("evidence.readingProgress.next")
                    pauseControl(p)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(cornerRadius: 12)
        } else {
            ProgressView().frame(maxWidth: .infinity, minHeight: 120)
                .accessibilityLabel("Counting your \(words.items)")
        }
    }

    private func countsRow(_ p: AppState.IngestProgress) -> some View {
        HStack(spacing: 12) {
            countTile("Read", max(0, p.filesDone - p.filesFailed), "checkmark.circle", .green)
            countTile("Still reading", max(0, p.filesTotal - p.filesDone), "hourglass", Theme.brand)
            countTile("Could not be read", p.filesFailed, "exclamationmark.circle", p.filesFailed > 0 ? .orange : .secondary)
        }
    }

    private func countTile(_ label: String, _ value: Int, _ icon: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(label, systemImage: icon).font(.caption).foregroundStyle(tint)
            Text(value.formatted()).font(.title2.weight(.bold)).monospacedDigit()
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// Reading that was paused (from the front panel's Stop or Pause) is resumed here; reading under way can be paused.
    @ViewBuilder
    private func pauseControl(_ p: AppState.IngestProgress) -> some View {
        if appState.ingestRunState == .paused {
            Text("Reading is paused.").font(.callout).foregroundStyle(.secondary)
            Button("Resume reading") { appState.resumeIngest() }
                .accessibilityIdentifier("evidence.readingProgress.resume")
        } else if p.parsing || p.embedding {
            Button("Pause reading") { appState.pauseIngest() }
                .help("Reading stops between files; nothing is left half-written. Resume here any time.")
                .accessibilityIdentifier("evidence.readingProgress.pause")
        }
    }

    private func go(_ next: ReadingProgressSummary.Next) {
        switch next {
        case .addFolder, .seeUnread: onNavigate(.sources)
        case .keepWorking, .openCases: onNavigate(.cases)
        }
    }

    // MARK: - Other work in the background

    @ViewBuilder
    private var backgroundLine: some View {
        let n = appState.activeProcesses.count
        if n > 0 {
            Label("The app is also working on \(n) other jobs in the background. You can keep working; Technical details… lists them.",
                  systemImage: "gearshape.2")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - A failed internal check: one calm line

    private var maintenanceRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "wrench.and.screwdriver").foregroundStyle(.secondary).accessibilityHidden(true)
            Text(ReadingProgressSummary.maintenanceLine).font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityIdentifier("evidence.readingProgress.maintenance")
    }

    // MARK: - The engine dashboard, one click away

    private var technicalRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Button("Technical details…") { showTechnical = true }
                .accessibilityIdentifier("evidence.readingProgress.technical")
            Text("The reading engine's own counters, background services and checks — for support or if something looks wrong.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var technicalSheet: some View {
        VStack(spacing: 0) {
            LiveDashboardView()
            Divider()
            HStack {
                Spacer()
                Button("Done") { showTechnical = false }.keyboardShortcut(.cancelAction)
            }
            .padding(10)
        }
        .platformFrame(minWidth: 900, minHeight: 640)
        .environment(appState)
    }

    // MARK: - Data

    private func refresh() async {
        progress = await appState.ingestProgress()
    }

    /// The counts are re-read every three seconds while the tab is open (the task ends when it closes).
    private func pollProgress() async {
        await refresh()
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(3))
            if Task.isCancelled { break }
            await refresh()
        }
    }

    private func checkMaintenance() async {
        maintenance = await HealthReportBuilder.build(appState: appState).worstStatus == .fail
    }
}
