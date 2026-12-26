//
//  GuideView.swift
//  Kalsmritikosh
//
//  The searchable offline help (App Store completion instructions §6.5–§6.6): one search field over every
//  `HelpRegistry` topic, the Get started guide first, then tasks, the nine recipes by profession, the
//  screens (each row also jumps to its screen), the words the app uses, reading results carefully, the
//  subscription and troubleshooting. Help links (`SurfaceOpener.openHelp`) land on their topic. Replay the
//  introduction and the sample tutorial from here. Copy lives in HelpRegistry / GuideContent, never here.
//

import SwiftUI

public struct GuideView: View {
    let onNavigate: (Destination) -> Void
    @State private var query = ""
    @State private var expanded: Set<String> = ["get-started"]
    @State private var highlighted: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(WorkProfile.personaKey, store: AppDefaults.store) private var personaRaw = ""
    @Environment(\.personaOverride) private var personaOverride

    public init(onNavigate: @escaping (Destination) -> Void) {
        self.onNavigate = onNavigate
    }

    private var persona: WorkPersona { _ = personaRaw; return PersonaEveryday.resolve(personaOverride) }

    /// Persona walk 2026-12-07 — a working day for this profession, naming the screens, with its recipe one click away.
    private var workingDay: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle(String(localized: "Your working day — \(persona.title)", bundle: L10n.bundle), "sun.max")
            Text(PersonaEveryday.workingDay(persona))
                .font(.callout).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                if let id = PersonaEveryday.recipeID(persona) {
                    Button { expanded.insert(id); highlighted = id; HelpNavigation.shared.pendingTopic = id } label: {
                        Label("Open your recipe", systemImage: "list.number")
                    }
                    .accessibilityIdentifier("help.openRecipe")
                }
                Button { onNavigate(.settings) } label: { Label("Change your work in Settings", systemImage: "person.crop.rectangle") }
                    .help("Settings ▸ Your work: the profession and the kind of case. Help, examples and tool names follow it; what the app finds does not change.")
            }
            .controlSize(.small)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(cornerRadius: 14)
        .accessibilityIdentifier("help.workingDay")
    }

    private var results: [HelpTopic] { HelpText.search(query) }
    private var searching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    public var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    if searching {
                        searchResults
                    } else {
                        workingDay
                        ForEach(HelpKind.allCases, id: \.self) { kind in
                            // Persona walk 2026-12-07: the person's own recipe first; every other one follows.
                            // CS3c: the topics in the interface language (the recipes are ordered by their English profession).
                            let ordered = kind == .persona ? PersonaEveryday.recipesFirst(HelpRegistry.topics(of: kind), persona: persona)
                                                           : HelpRegistry.topics(of: kind)
                            let topics = ordered.map(\.localized)
                            if !topics.isEmpty { section(kind: kind, topics: topics) }
                        }
                        caseTemplates
                    }
                }
                .padding(20)
            }
            .onReceive(NotificationCenter.default.publisher(for: .kalsmritikoshOpenHelp)) { note in
                if let id = note.object as? String { show(id, proxy) }
            }
            // D-1: a link pressed on another screen arrives before the Guide exists; the pending topic is
            // consumed once the Guide is on screen.
            .onAppear { if let id = HelpNavigation.shared.pendingTopic { show(id, proxy) } }
            .onChange(of: HelpNavigation.shared.pendingTopic) { _, id in if let id { show(id, proxy) } }
        }
        .accessibilityIdentifier("help.guide")
    }

    /// Expand, highlight and scroll to a topic; clears the pending request.
    private func show(_ id: String, _ proxy: ScrollViewProxy) {
        guard HelpRegistry.topic(id) != nil else { HelpNavigation.shared.pendingTopic = nil; return }
        query = ""
        expanded.insert(id)
        highlighted = id
        HelpNavigation.shared.pendingTopic = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            if reduceMotion { proxy.scrollTo(id, anchor: .top) } else { withAnimation { proxy.scrollTo(id, anchor: .top) } }
        }
    }

    // MARK: - Header: title, search, replay

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Help")
                .font(Theme.display(24, .bold))
                .foregroundStyle(Theme.brandGradient())
            Text("Searchable, offline, and current with this version. Investigations Made Easy answers only from the documents you add; every claim carries a citation you can open — and a document can still be wrong, so the last check is yours.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search help — for example “export”, “refund”, “namesake”, “cancel trial”", text: $query)
                    .textFieldStyle(.plain)
                    .accessibilityLabel("Search help")
                    .accessibilityIdentifier("help.search")
                if searching {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                        .accessibilityLabel("Clear search")
                }
            }
            .padding(10)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
            // Persona walk follow-up 2026-12-08: the buttons go onto two lines when one line would cut them off
            // ("Replay the tutoria…" in a window 860 pt wide).
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { tutorialButtons; otherButtons }
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 12) { tutorialButtons }
                    HStack(spacing: 12) { otherButtons }
                }
            }
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .cardSurface(cornerRadius: 16, tint: Theme.brand)
    }

    /// The three tutorials, each replayed in the isolated sample case.
    @ViewBuilder private var tutorialButtons: some View {
        Button { HelpTutorial.replay() } label: { Label("Replay the tutorial (sample case)", systemImage: "graduationcap") }
            .help("Opens the isolated sample case and walks the path from documents to an exported report. Your own documents are not touched.")
            .accessibilityIdentifier("help.replayTutorial")
        Button { HelpTutorial.replay(.caseMap) } label: { Label("Replay the case map tutorial", systemImage: "map") }
            .help("Opens the isolated sample case and walks the case map from the question to the report, one step at a time. Your own documents are not touched.")
            .accessibilityIdentifier("help.replayMapTutorial")
        // S12 (HELP-02) — the first-case guide: report → point → question → action → result → deeper point, with brief,
        // search, money and history; manual steps, replayable, in the sample case only.
        Button { HelpTutorial.replay(.smartMap) } label: { Label("Replay the Smart Map Guide", systemImage: "point.3.connected.trianglepath.dotted") }
            .caseMapControlHelp("Replay the Smart Map Guide")
            .accessibilityIdentifier("help.replaySmartMapGuide")
    }

    /// The keyboard list, the introduction and the support page.
    @ViewBuilder private var otherButtons: some View {
        Button { SurfaceOpener.openHelp("task-case-map-keyboard") } label: { Label("Case map keyboard shortcuts", systemImage: "keyboard") }
            .help("The keys of the case map and how the list does everything the map does.")
            .accessibilityIdentifier("help.caseMapKeyboard")
        Button { SurfaceOpener.replayOnboarding() } label: { Label("Replay the introduction", systemImage: "hand.wave") }
            .help("Shows the first-run introduction again. It changes nothing unless you choose to.")
            .accessibilityIdentifier("help.replayIntro")
        Link(destination: HelpLinks.support) { Label("Support", systemImage: "lifepreserver") }
            .help("The support page: what to include in a report without sending any document.")
    }

    // MARK: - Sections

    private var searchResults: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(Self.resultsTitle(count: results.count, query: query), "text.magnifyingglass")
            if results.isEmpty {
                Text("Try another word, or the screen’s name. The support page explains how to ask for help without sending your documents.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ForEach(results) { topic in topicRow(PersonaEveryday.personalised(topic, persona), forceExpanded: true) }
        }
    }

    private func section(kind: HelpKind, topics: [HelpTopic]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(HelpText.kindTitle(kind), kind.symbol)
            if kind == .persona {
                Text("Each recipe is derived from the jobs the profession ships with and their documentation: prerequisites, steps, the work product, what you review, and the professional limits.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            // Persona walk follow-up 2026-12-08: the controls under the names this person's screens show ("New matter…").
            ForEach(topics) { topic in topicRow(PersonaEveryday.personalised(topic, persona), forceExpanded: false) }
        }
    }

    @ViewBuilder
    private func topicRow(_ topic: HelpTopic, forceExpanded: Bool) -> some View {
        let isOpen = forceExpanded || expanded.contains(topic.id)
        VStack(alignment: .leading, spacing: 8) {
            Button {
                if expanded.contains(topic.id) { expanded.remove(topic.id) } else { expanded.insert(topic.id) }
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: topic.destination?.icon ?? topic.kind.symbol)
                        .scaledFont(15, weight: .semibold, relativeTo: .body)
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(Theme.brandGradient(), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(topic.title).font(.callout.weight(.semibold)).multilineTextAlignment(.leading)
                        Text(topic.summary).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: isOpen ? "chevron.down" : "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(topic.title)
            .accessibilityHint(isOpen ? "Collapse" : "Expand")
            .accessibilityAddTraits(isOpen ? [.isSelected] : [])

            if isOpen && (!topic.steps.isEmpty || !topic.notes.isEmpty || topic.destination != nil) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(topic.steps.enumerated()), id: \.offset) { i, step in
                        HStack(alignment: .top, spacing: 8) {
                            Text("\(i + 1).").font(.caption.weight(.bold)).foregroundStyle(Theme.brand).frame(width: 22, alignment: .trailing)
                            Text(step).font(.caption).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    ForEach(topic.notes, id: \.self) { note in
                        Text(note).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    if let dest = topic.destination {
                        Button { onNavigate(dest) } label: { Label("Open \(dest.title)", systemImage: "arrow.right.circle") }
                            .controlSize(.small)
                            .accessibilityIdentifier("help.open.\(dest.rawValue)")
                    }
                }
                .padding(.leading, 42)
            }
        }
        .padding(12)
        .cardSurface(cornerRadius: 12)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(highlighted == topic.id ? Theme.brand : .clear, lineWidth: 1.5))
        .id(topic.id)
        .accessibilityIdentifier("help.topic.\(topic.id)")
    }

    /// U-3 — how each kind of investigation is set up, from the same templates a new case uses.
    private var caseTemplates: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(String(localized: "Case templates", bundle: L10n.bundle), "folder.badge.person.crop")
            Text("What a new case of each kind starts with: method, evidence to collect, interviews, usual tasks and retention. The app organises, finds and documents — the decisions are yours.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ForEach(CaseTemplate.all) { t in
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 6) {
                        // CS3c: the labels follow the interface; the templates' own text is the template's recorded wording.
                        if let m = t.plan.method { Text("How: \(m)") }
                        if let e = t.plan.evidenceToCollect { Text("Evidence: \(e)") }
                        if let i = t.plan.interviewsToHold { Text("Interviews: \(i)") }
                        Text("Usual tasks:").fontWeight(.semibold)
                        ForEach(t.tasks, id: \.title) { task in
                            Text(Self.templateTaskLine(task.title, dueInDays: task.dueInDays))
                        }
                        Text("Retention: \(t.retentionPolicy)").foregroundStyle(.secondary)
                    }
                    .font(.caption).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
                } label: {
                    Text(t.title).font(.callout.weight(.semibold))
                }
                .padding(12)
                .cardSurface(cornerRadius: 12)
            }
            Button { onNavigate(.cases) } label: { Label("Open Cases", systemImage: "arrow.right.circle") }
        }
    }

    /// The search results' heading: a count with its plural forms, or the query that found nothing.
    static func resultsTitle(count: Int, query: String) -> String {
        if count == 0 { return String(localized: "No help topic matches “\(query)”", bundle: L10n.bundle) }
        return String(localized: "\(count) help topics", bundle: L10n.bundle, comment: "Help search: how many topics match (plural forms)")
    }

    /// One usual task of a case template, with the day it is due when it has one.
    static func templateTaskLine(_ title: String, dueInDays: Int?) -> String {
        guard let d = dueInDays else { return "• \(title)" }
        return String(localized: "• \(title) — day \(d)", bundle: L10n.bundle, comment: "A case template's usual task and the day it is due")
    }

    private func sectionTitle(_ text: String, _ icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).foregroundStyle(Theme.brand)
            Text(text).font(.headline)
            Spacer()
        }
        .accessibilityAddTraits(.isHeader)
    }
}

#if DEBUG
#Preview("Guide") {
    GuideView(onNavigate: { _ in })
        .environment(AppState())
        .platformFrame(width: 1040, height: 720)
}
#endif
