//
//  LanguageChooser.swift
//  Kalsmritikosh
//
//  CS3 (owner instructions 2026-12-10, Language and Country §1–§2): the display language, chosen on first setup (before
//  the profession, which it does not depend on) and in Settings ▸ Your work. Native names, "Same as this Mac" first, and
//  the honest limit: the change applies when the app starts again, so it offers "Relaunch now". The language changes the
//  app's words only — never a document, a quotation, a case's country or its procedure.
//

import SwiftUI
import os

struct LanguageChooser: View {
    /// Shorter text for the first-setup screen.
    var compact = false
    @State private var choice: String = InterfaceLanguage.chosen()?.rawValue ?? InterfaceLanguage.systemChoice
    @State private var pendingRelaunch = InterfaceLanguage.needsRelaunch()

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Language", tableName: "Shell", comment: "Heading of the display language chooser.")
                .font(.headline)
            if !compact {
                Text("The language of the app's menus, buttons, messages and help. Your documents, their quotations, names and case numbers are never translated, and a case keeps its own country and procedure.", tableName: "Shell", comment: "Explanation under the language chooser in Settings.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Picker(selection: $choice) {
                Text(Self.systemLabel).tag(InterfaceLanguage.systemChoice)
                Divider()
                // Native names, never translated: a person can always find their own language.
                ForEach(AppLanguage.allCases) { lang in
                    Text(verbatim: lang.nativeName).tag(lang.rawValue)
                }
            } label: {
                Text("Display language", tableName: "Shell", comment: "Label of the display language picker (VoiceOver).")
            }
            .labelsHidden()
            .fixedSize()
            .accessibilityLabel(Text("Display language", tableName: "Shell", comment: "Label of the display language picker (VoiceOver)."))
            .accessibilityIdentifier("language.choice")
            .onChange(of: choice) { _, raw in
                pendingRelaunch = InterfaceLanguage.choose(AppLanguage(rawValue: raw))
            }
            if pendingRelaunch {
                HStack(spacing: 8) {
                    Text("The new language is used when the app starts again. Your cases and documents stay exactly as they are.", tableName: "Shell", comment: "Shown after choosing another display language.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    #if os(macOS)   // an iOS app cannot reopen itself; the person closes and opens it
                    Button {
                        AppRelaunch.relaunch(reason: "interface language")
                    } label: {
                        Text("Relaunch now", tableName: "Shell", comment: "Button: quit and reopen the app so the new display language is used.")
                    }
                    .help(Text("Quits and reopens the app in the chosen language. Nothing you are working on is lost: every change is already saved.", tableName: "Shell", comment: "Tooltip of the Relaunch now button."))
                    .accessibilityIdentifier("language.relaunch")
                    #endif
                }
            }
            if choice != AppLanguage.en.rawValue && !(choice == InterfaceLanguage.systemChoice && InterfaceLanguage.atNextLaunch() == .en) {
                Text("Translations other than English are drafts until a native professional has reviewed them.", tableName: "Shell", comment: "Honest note under the language chooser when a language other than English is chosen.")
                    .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// "Same as this Mac (Deutsch)" — the system option names the language it resolves to, in that language's own name.
    static var systemLabel: String {
        let lang = InterfaceLanguage.systemResolved()
        return String(localized: "language.system", defaultValue: "Same as this Mac (\(lang.nativeName))", table: "Shell", bundle: L10n.bundle,
                      comment: "First option of the display language chooser: follow the Mac's language. The argument is that language's own name.")
    }
}

/// Quit and reopen the app (the interface language, the sample library).
enum AppRelaunch {
    @MainActor static func relaunch(reason: String) {
        #if canImport(AppKit)
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { _, error in
            if let error {
                KalsmritikoshLog.app.error("Relaunch (\(reason, privacy: .public)) failed: \(String(describing: error), privacy: .public)")
                return
            }
            Task { @MainActor in NSApp.terminate(nil) }
        }
        #endif
    }
}
