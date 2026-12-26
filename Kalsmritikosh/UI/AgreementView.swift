//
//  AgreementView.swift
//  Kalsmritikosh
//
//  Owner 2026-12-24 — the agreement asked before the app is used (AgreementGate): the key points, links to the Terms of
//  Use and the Privacy Policy, a tick box, Agree and continue (enabled only once ticked) or Quit.
//

import SwiftUI
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

/// Shows the agreement in the window until it is given, then the app.
struct AgreementGated<Content: View>: View {
    @State private var mustAsk = AgreementGate.mustAsk()
    @ViewBuilder var content: Content

    var body: some View {
        if mustAsk {
            AgreementView { mustAsk = false }
        } else {
            content
        }
    }
}

struct AgreementView: View {
    var onAgree: () -> Void
    @State private var ticked = false
    private let earlier = AgreementGate.acceptedEarlierVersion()

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(earlier == nil ? AgreementGate.title : AgreementGate.changedTitle)
                        .font(.largeTitle.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    if let earlier {
                        Text("You agreed to version \(earlier). Please read the points again and agree to version \(AgreementGate.currentVersion) to continue.")
                            .foregroundStyle(.secondary)
                    }
                    Text(AgreementGate.intro).foregroundStyle(.secondary)
                    ForEach(Array(AgreementGate.shownPoints.enumerated()), id: \.offset) { _, point in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: "checkmark.circle").foregroundStyle(.tint).accessibilityHidden(true)
                            Text(point).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    HStack(spacing: 16) {
                        Link("Read the Terms of Use", destination: HelpLinks.terms)
                        Link("Read the Privacy Policy", destination: HelpLinks.privacy)
                    }
                    .padding(.top, 4)
                    Text("Terms version \(AgreementGate.currentVersion). The English text governs.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: 640, alignment: .leading)
                .padding(32)
                .frame(maxWidth: .infinity)
            }
            Divider()
            #if os(macOS)
            HStack {
                Toggle(AgreementGate.checkbox, isOn: $ticked)
                    .toggleStyle(.platformCheckbox)
                    .accessibilityIdentifier("agreement.checkbox")
                Spacer()
                #if os(macOS)   // iOS apps have no Quit (the person leaves the app instead)
                Button(AgreementGate.quitButton) { NSApp.terminate(nil) }
                    .accessibilityIdentifier("agreement.quit")
                #endif
                Button(AgreementGate.agreeButton) {
                    AgreementGate.accept()
                    onAgree()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!ticked)
                .accessibilityIdentifier("agreement.agree")
            }
            .padding(16)
            #else
            // iPhone and iPad: the switch on its own row, then a full-width Agree (a switch fills its row).
            VStack(spacing: 12) {
                Toggle(AgreementGate.checkbox, isOn: $ticked)
                    .accessibilityIdentifier("agreement.checkbox")
                Button {
                    AgreementGate.accept()
                    onAgree()
                } label: {
                    Text(AgreementGate.agreeButton).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!ticked)
                .accessibilityIdentifier("agreement.agree")
            }
            .padding(16)
            #endif
        }
        .platformFrame(minWidth: 640, minHeight: 520)
        // The screen's identifier on its container only: each control keeps its own (as 2ade0bd4 for the scan review).
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("agreement.screen")
    }
}
