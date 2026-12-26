//
//  ViewerAgreement.swift
//  KalsmritikoshViewer
//
//  Owner 2026-12-24 — the iPhone/iPad app asks for the same agreement as the Mac before it is used (the Mac's
//  Kalsmritikosh/Core/AgreementGate.swift; AgreementGateTests keeps the points in step): the key points, links to the
//  Terms of Use and the Privacy Policy, a switch "I have read and agree …" and Agree and continue. The version and the time
//  are kept on the device; a new terms version asks again. The phone app has no AI and sends nothing itself, so its fourth
//  point says that instead of the Mac's.
//

import SwiftUI

enum ViewerAgreement {
    /// The terms' version agreed to — the Mac's LegalNotice.termsVersion (AgreementGateTests checks they are equal).
    static let version = "1.17 (2026-12-24)"
    static let versionKey = "kalsmritikosh.agreement.version"
    static let acceptedAtKey = "kalsmritikosh.agreement.acceptedAt"
    static let terms = URL(string: "https://sasmalgiri.github.io/kalsmritikosh/terms.html")!
    static let privacy = URL(string: "https://sasmalgiri.github.io/kalsmritikosh/privacy.html")!

    static func isAccepted(_ defaults: UserDefaults = .standard) -> Bool { defaults.string(forKey: versionKey) == version }

    static func accept(_ defaults: UserDefaults = .standard, at date: Date = Date()) {
        defaults.set(version, forKey: versionKey)
        defaults.set(ISO8601DateFormatter().string(from: date), forKey: acceptedAtKey)
    }

    /// The DEBUG UI tests drive other screens and pass `--ui-skip-agreement`; a Release build always asks until agreed.
    static func mustAsk(_ defaults: UserDefaults = .standard, arguments: [String] = CommandLine.arguments) -> Bool {
        #if DEBUG
        if arguments.contains("--ui-skip-agreement") { return false }
        #endif
        return !isAccepted(defaults)
    }

    static let title = "Before you start"
    static let intro = "Please read these points. The Terms of Use and the Privacy Policy give them in full."
    static let points: [String] = [
        "This app helps you organise and question your own documents. It is a tool, not an authority: it is not legal, financial, medical or other professional advice, it gives no legal opinion, and it does not decide any finding, guilt or outcome — every conclusion is yours.",
        "Readings of photos and scans, and anything the Mac app's AI produced, can be incomplete or wrong. Check every fact against the original documents before you rely on it, file it, publish it or share it.",
        "You are responsible for the files you add, for having the right to use them, and for the personal data of other people in them — including a lawful basis under the data-protection law that applies to you (for example the GDPR, the UK GDPR, India's DPDP Act or US state privacy laws).",
        "This app has no AI and sends nothing over the network itself. Your cases stay on this device, and in a sync folder only if you choose one; what you share or export goes where you send it.",
        "Where anything in the app informs a decision about a person — legal, employment, insurance, credit, policing or similar — a qualified person must review it first. Never use it as the only basis for such a decision.",
        "You must be 18 or older. The app is provided “as is”: the publisher gives no warranty and limits liability as the Terms of Use say, as far as the law where you live allows.",
    ]
    /// The agreement is given to the English text (it governs; this release is English only), so its words are constants
    /// here rather than catalogue keys.
    static let versionLine = "Terms version \(version). The English text governs."
    static let checkbox = "I have read and agree to the Terms of Use and the Privacy Policy"
    static let agreeButton = "Agree and continue"
}

/// Shows the agreement until it is given, then the app.
struct ViewerAgreementGated<Content: View>: View {
    @State private var mustAsk = ViewerAgreement.mustAsk()
    @ViewBuilder var content: Content

    var body: some View {
        if mustAsk {
            ViewerAgreementView { mustAsk = false }
        } else {
            content
        }
    }
}

struct ViewerAgreementView: View {
    var onAgree: () -> Void
    @State private var agreed = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(ViewerAgreement.intro).foregroundStyle(.secondary)
                    ForEach(Array(ViewerAgreement.points.enumerated()), id: \.offset) { _, point in
                        Label { Text(point) } icon: { Image(systemName: "checkmark.circle") }
                    }
                }
                Section {
                    Link("Read the Terms of Use", destination: ViewerAgreement.terms)
                    Link("Read the Privacy Policy", destination: ViewerAgreement.privacy)
                } footer: {
                    Text(ViewerAgreement.versionLine)
                }
            }
            .navigationTitle(ViewerAgreement.title)
            // The tick box and Agree stay in view under the points (in the list they were below the fold, out of sight
            // and out of the accessibility tree until scrolled to — CI 51576535815).
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    Toggle(ViewerAgreement.checkbox, isOn: $agreed)
                        .accessibilityIdentifier("agreement.checkbox")
                    Button {
                        ViewerAgreement.accept()
                        onAgree()
                    } label: {
                        Text(ViewerAgreement.agreeButton).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!agreed)
                    .accessibilityIdentifier("agreement.agree")
                }
                .padding()
                .background(.bar)
            }
        }
        // The screen's identifier on its container only: each control keeps its own (as 2ade0bd4 for the scan review).
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("agreement.screen")
    }
}
