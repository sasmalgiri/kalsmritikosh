//
//  WorkProfilePicker.swift
//  Kalsmritikosh
//
//  Owner 2026-12-06 — the one persona chooser and the one subject chooser (WorkProfile), used in the introduction, the first
//  launch, and Settings ▸ Your work. Choosing a persona picks its usual subject; either can be changed. The choice tailors
//  which tools come first and what a new case starts with; answers and evidence are the same for everyone.
//

import SwiftUI

struct WorkProfilePicker: View {
    @Binding var persona: WorkPersona?
    @Binding var subject: String
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your work").font(.headline)
            Text("Pick the closest. It puts the tools you use every day first, uses your words, and sets up each new case the way you work. You can change it any time in Settings ▸ Your work.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: compact ? 220 : 260), spacing: 8)], alignment: .leading, spacing: 8) {
                ForEach(WorkProfile.offered(contentCreator: ProductModuleFlags.isEnabled(.contentCreatorPersona))) { p in
                    Button {
                        persona = p
                        subject = p.defaultSubject
                    } label: {
                        card(title: p.title, detail: p.everyday, chosen: persona == p)
                    }
                    .buttonStyle(.plain)
                    // GUI walk 2026-12-08: macOS reported these cards as nine unnamed buttons — VoiceOver now reads the
                    // profession, what it covers, and whether it is the chosen one.
                    .accessibilityLabel(p.title)
                    .accessibilityHint(p.everyday)
                    .accessibilityAddTraits(persona == p ? .isSelected : [])
                    .accessibilityIdentifier("workProfile.persona.\(p.rawValue)")
                }
            }
            Text("What it is about").font(.headline).padding(.top, 4)
            Picker("What it is about", selection: $subject) {
                ForEach(CaseTemplate.all) { Text($0.displayTitle).tag($0.id) }
            }
            .labelsHidden()
            .accessibilityIdentifier("workProfile.subject")
            // CS2 (owner 2026-12-10) — the default working country: suggested from this Mac's region setting, confirmed here.
            WorkingCountrySection().padding(.top, 4)
            if let p = persona {
                Text(p.caseNoun.profileSummary(subject: CaseTemplate.template(id: subject)?.displayTitle ?? String(localized: "workProfile.emptyPlan", defaultValue: "An empty plan", table: "Shell", bundle: L10n.bundle, comment: "Your work: the subject name when no subject is chosen."),
                                               outputs: p.outputs.map { $0.label(for: p) }.formatted(.list(type: .and))))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func card(title: String, detail: String, chosen: Bool) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            if chosen { Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint) }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .stroke(chosen ? Color.accentColor.opacity(0.5) : Color.primary.opacity(0.08), lineWidth: 1))
    }
}

/// The first-launch sheet and Settings ▸ Your work: the picker with a Save.
struct WorkProfileSheet: View {
    let onDone: () -> Void
    @State private var persona: WorkPersona? = WorkProfile.persona(AppDefaults.store)
    @State private var subject: String = WorkProfile.subject(AppDefaults.store) ?? "internal"

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ScrollView { WorkProfilePicker(persona: $persona, subject: $subject).padding(.trailing, 6) }
            HStack {
                Spacer()
                Button("Later") { onDone() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("workProfile.later")
                Button("Save") {
                    if let persona { WorkProfile.choose(persona: persona, subject: subject, AppDefaults.store); ModulePreset.apply(persona: persona.sidebarFocus) }
                    onDone()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(persona == nil)
                .accessibilityIdentifier("workProfile.save")
            }
        }
        .padding(18)
        // 2026-12-08 GUI walk: without an ideal and a largest height the scrolling list asked for its whole height and the
        // window grew to 1,909 points on a 956-point laptop screen — Save and Later were below the screen's edge.
        .platformFrame(minWidth: 620, idealWidth: 700, minHeight: 420, idealHeight: 600, maxHeight: 680)
    }
}

/// Settings ▸ Your work: the same chooser, saved as it changes.
struct YourWorkSection: View {
    @State private var persona: WorkPersona? = WorkProfile.persona(AppDefaults.store)
    @State private var subject: String = WorkProfile.subject(AppDefaults.store) ?? "internal"
    /// Map story P1 (owner 2026-12-09): Apple symbols by default; emoji on request. VoiceOver reads the kind's words either way.
    @AppStorage(CaseMapPictureStyle.key, store: AppDefaults.store) private var mapPictures = CaseMapPictureStyle.symbols.rawValue

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // CS3 (owner 2026-12-10): the display language, independent of the profession and the working country.
            // Owner 2026-12-22: English only in this release — the chooser returns when the other languages are on.
            if InterfaceLanguage.otherLanguagesOn {
                LanguageChooser()
                Divider()
            }
            WorkProfilePicker(persona: $persona, subject: $subject, compact: true)
                .onChange(of: persona) { _, p in save(p) }
                .onChange(of: subject) { _, _ in save(persona) }
            Picker("Pictures on the map", selection: $mapPictures) {
                ForEach(CaseMapPictureStyle.allCases) { Text($0.label).tag($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            .help("How each kind of item is marked on the case map: Apple's symbols, or emoji. The words and the list are the same either way.")
            .accessibilityIdentifier("settings.map.pictures")
        }
    }

    private func save(_ p: WorkPersona?) {
        guard let p else { return }
        WorkProfile.choose(persona: p, subject: subject, AppDefaults.store)
        ModulePreset.apply(persona: p.sidebarFocus)   // switches ON this role's tools; never off
    }
}
