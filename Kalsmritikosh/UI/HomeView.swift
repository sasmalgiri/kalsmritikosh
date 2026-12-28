//
//  HomeView.swift
//  Kalsmritikosh
//
//  The landing surface (mirrors ReCreateHistory's HomeScreen): a hero, an
//  "add documents" call-to-action, and — until a profession is chosen — the one chooser of the professions
//  (the same as the introduction and Settings ▸ Your work; L8, 2026-12-07).
//

import SwiftUI

public struct HomeView: View {
    @Environment(AppState.self) private var appState
    /// Drives the RootView router so persona links jump to a screen.
    let onNavigate: (Destination) -> Void

    public init(onNavigate: @escaping (Destination) -> Void) {
        self.onNavigate = onNavigate
    }

    private let columns = [GridItem(.adaptive(minimum: 300), spacing: 16)]
    /// Chosen persona (shared with the sidebar). Empty → show the chooser.
    @AppStorage("kalsmritikosh.persona") private var personaID: String = ""
    /// Persona walk 2026-12-07: the two ways into the work in the person's own words ("Start a matter").
    @AppStorage(WorkProfile.personaKey, store: AppDefaults.store) private var workPersonaRaw = ""
    private var words: ShellWords { _ = workPersonaRaw; return .current() }
    /// Filters the persona's work cards.
    @State private var workSearch: String = ""
    /// Data-grounded suggestions derived from the user's own ledger.
    @State private var suggestions: [SuggestedQuestion] = []

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                hero
                if personaID.isEmpty {
                    // No focus chosen yet. L8 (one count everywhere): the same chooser as the introduction and
                    // Settings ▸ Your work, with every profession offered — choosing one saves it (WorkProfile.choose
                    // writes the focus this screen reads), and the workbench follows.
                    YourWorkSection()
                        .padding(14)
                        .cardSurface(cornerRadius: 12)
                } else {
                    workbench
                }
            }
            .padding(20)
        }
        .task(id: personaID) {
            guard !personaID.isEmpty else { suggestions = []; return }
            suggestions = await appState.suggestedQuestions(for: personaID)
        }
    }

    // MARK: - Persona workbench (task cards for the chosen persona)

    private var workbench: some View {
        let works = PersonaWorkCatalog.works(for: personaID)
        let q = workSearch.trimmingCharacters(in: .whitespaces).lowercased()
        let filtered = q.isEmpty ? works : works.filter { $0.searchText.contains(q) }
        return VStack(alignment: .leading, spacing: 14) {
            if !suggestions.isEmpty {
                archiveSuggestions
            }
            HStack(spacing: 8) {
                Text("Your tasks").font(.title3.bold())
                Spacer()
            }
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search your tasks…", text: $workSearch)
                    .textFieldStyle(.plain)
                if !workSearch.isEmpty {
                    Button { workSearch = "" } label: { Label("Clear", systemImage: "xmark.circle.fill").labelStyle(.iconOnly).foregroundStyle(.secondary) }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(Color.primary.opacity(0.05), in: Capsule())
            .overlay(Capsule().stroke(Theme.brand.opacity(0.15), lineWidth: 1))

            if filtered.isEmpty {
                Text("No matching task. Try the sidebar, or clear the search.")
                    .font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center).padding(.vertical, 30)
            } else {
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(filtered) { workCard($0) }
                }
            }
        }
    }

    /// "Questions from your archive" — grounded in the user's own ledger, tap to ask.
    private var archiveSuggestions: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.caption).foregroundStyle(Theme.brand)
                    .accessibilityHidden(true)   // decorative
                Text("Questions from your archive")
                    .font(.subheadline.weight(.semibold))
            }
            Text("Answers come only from what your documents say — tap to ask.")
                .font(.caption2).foregroundStyle(.secondary)
            ForEach(suggestions) { s in
                Button {
                    appState.pendingAskQuestion = s.text
                    onNavigate(.ask)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.turn.down.right")
                            .font(.caption2).foregroundStyle(Theme.brand)
                            .accessibilityHidden(true)   // decorative
                        Text(s.text).font(.callout).foregroundStyle(.primary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 6).padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(cornerRadius: 14, tint: Theme.brand)
    }

    private func workCard(_ w: PersonaWork) -> some View {
        Button { run(w) } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: w.icon)
                        .scaledFont(16, weight: .semibold, relativeTo: .body)
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(Theme.brandGradient(), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .accessibilityHidden(true)   // decorative: the card's title is read
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.forward.circle.fill")
                        .foregroundStyle(Theme.brand.opacity(0.5))
                        .accessibilityHidden(true)
                }
                Text(w.title).font(.headline).multilineTextAlignment(.leading)
                Text(w.subtitle).font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 128, alignment: .topLeading)
            .cardSurface(cornerRadius: 14)
        }
        .buttonStyle(.plain)
    }

    private func run(_ w: PersonaWork) {
        switch w.action {
        case .open(let dest):
            onNavigate(dest)
        case .ask(let question):
            appState.pendingAskQuestion = question
            onNavigate(.ask)
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .scaledFont(22, weight: .bold, relativeTo: .title2)
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Theme.brandGradient(), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityHidden(true)   // decorative
                VStack(alignment: .leading, spacing: 2) {
                    Text("Investigations Made Easy")
                        .font(Theme.display(26, .bold))
                        .minimumScaleFactor(0.6)   // a phone's width cut it to "Investigations Ma…" (2026-12-28)
                        .foregroundStyle(Theme.brandGradient())
                    Text("Ask your documents, see who paid whom and when, and export a report where every statement shows its source.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            // Investigator workflow review 2026-10-30, I9: the two ways into the work sit on the
            // main surface — start a matter, or go back to one — before anything else.
            // L8 (2026-12-08): in one row when they fit; stacked under each other at a larger text size or in a
            // narrow window, so no button is cut off.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { heroActions }
                VStack(alignment: .leading, spacing: 8) { heroActions }
            }
            Text("Answers come only from the documents you add — the same for every profession.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Divider()
            // The four promises — each one answers the loudest complaint
            // users voice about the incumbent tools (subscription shock,
            // cloud exposure, export lock-in, weeks-long learning curves).
            PlatformButtonRow(alignment: .top, spacing: 16) {   // iPhone: one under the other (four columns were 80 pt)
                promise("lock.shield", "Private by default",
                        "In Private mode your documents are read on this Mac and the app opens no connection for them. Online AI is optional — an AI plan or your own Anthropic key — and asks once per case before that case's documents go.")
                promise("creditcard", "Four plans",
                        "Workbench (14-day trial), AI Included, AI Pro or Highest Precision, monthly or yearly — all nine professions in each. Cancel any time; your work stays readable and exportable.")
                promise("square.and.arrow.up", "No lock-in",
                        "Export everything — Word, Excel, PDF, CSV — any time. Your data stays yours.")
                promise("checkmark.seal", "Answers you can check",
                        "Every answer cites the exact document behind it — click and see the source.")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .cardSurface(cornerRadius: 16, tint: Theme.brand)
    }

    /// Home's first buttons, in order: start, resume, add documents, ask, the guide (L2 surface counts:
    /// LovableProgramTests.l2SurfaceCounts).
    @ViewBuilder private var heroActions: some View {
        Button {
            // Love programme L1 (2026-12-06): one way to start — the same "New case…" sheet as Cases and the menu.
            AppDefaults.store.set(true, forKey: FirstCaseEntry.pendingKey)
            onNavigate(.cases)
        } label: {
            Label(words.startLabel, systemImage: "play.fill")
        }
        .buttonStyle(.borderedProminent)
        .tint(Theme.brand)
        .help(words.noun.homeStartHelp())
        .accessibilityIdentifier("home.startInvestigation")

        Button {
            onNavigate(.cases)
        } label: {
            Label(words.resumeLabel, systemImage: "folder.badge.person.crop")
        }
        .buttonStyle(.bordered)
        .help(words.noun.homeResumeHelp())
        .accessibilityIdentifier("home.resumeCase")

        Button {
            onNavigate(.sources)
        } label: {
            Label("Add your documents", systemImage: "folder.badge.plus")
        }
        .buttonStyle(.bordered)

        Button {
            onNavigate(.ask)
        } label: {
            Label("Ask a question", systemImage: "bubble.left.and.text.bubble.right")
        }
        .buttonStyle(.bordered)

        Button {
            onNavigate(.guide)
        } label: {
            Label("Full guide", systemImage: "book")
        }
        .buttonStyle(.borderless)
    }

    private func promise(_ icon: String, _ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.semibold))
            Text(PlatformWording.device(detail))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
