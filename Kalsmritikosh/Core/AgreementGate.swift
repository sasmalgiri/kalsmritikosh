//
//  AgreementGate.swift
//  Kalsmritikosh
//
//  Owner 2026-12-24 ("so our app is comply all world guidline. declimer, aggrement click etc."): before the app is used,
//  the person reads the key points, ticks "I have read and agree to the Terms of Use and the Privacy Policy" and clicks
//  Agree and continue (an express agreement, not only "by using you agree"). The version agreed to and the time are kept
//  on this Mac; when the terms' version changes, the agreement is asked again. Quit leaves the app unused.
//  The iPhone/iPad app shows the same points (KalsmritikoshViewer/ViewerAgreement.swift; AgreementGateTests keeps them in step).
//

import Foundation

public nonisolated enum AgreementGate {
    static let versionKey = "kalsmritikosh.agreement.version"
    static let acceptedAtKey = "kalsmritikosh.agreement.acceptedAt"

    /// The version the person must agree to: the terms' version (LegalNotice.termsVersion).
    public static var currentVersion: String { LegalNotice.termsVersion }

    /// Whether the current terms were agreed to on this Mac.
    public static func isAccepted(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.string(forKey: versionKey) == currentVersion
    }

    /// An earlier version was agreed to (the terms changed since): the screen says so.
    public static func acceptedEarlierVersion(_ defaults: UserDefaults = .standard) -> String? {
        guard let v = defaults.string(forKey: versionKey), v != currentVersion else { return nil }
        return v
    }

    /// Records the agreement: the version and the time (ISO 8601, UTC).
    public static func accept(_ defaults: UserDefaults = .standard, at date: Date = Date()) {
        defaults.set(currentVersion, forKey: versionKey)
        defaults.set(ISO8601DateFormatter().string(from: date), forKey: acceptedAtKey)
    }

    /// When the current agreement was given, for Settings ▸ Legal & Privacy.
    public static func acceptedAt(_ defaults: UserDefaults = .standard) -> Date? {
        guard isAccepted(defaults), let s = defaults.string(forKey: acceptedAtKey) else { return nil }
        return ISO8601DateFormatter().date(from: s)
    }

    /// Whether the screen is shown at this launch. The DEBUG automated walks and UI tests start each run as a first
    /// launch (UITestIsolation clears the preferences) and drive other screens, so they skip it unless they ask for it
    /// with `--ui-show-agreement`; a Release build always shows it until it is agreed to.
    public static func mustAsk(_ defaults: UserDefaults = .standard, arguments: [String] = CommandLine.arguments) -> Bool {
        #if DEBUG
        if arguments.contains("--ui-test") && !arguments.contains("--ui-show-agreement") { return false }
        #endif
        return !isAccepted(defaults)
    }

    public static let title = "Before you start"
    public static let changedTitle = "The Terms of Use have changed"
    public static let intro = "Please read these points. The Terms of Use and the Privacy Policy give them in full."

    /// The key points, in the order shown (Mac). Each is a plain statement of what the terms and policy say.
    public static let points: [String] = [
        "This app helps you organise and question your own documents. It is a tool, not an authority: it is not legal, financial, medical or other professional advice, it gives no legal opinion, and it does not decide any finding, guilt or outcome — every conclusion is yours.",
        "AI answers can be incomplete or wrong, even when they cite a source. In the publisher's own tests on 60 fictional cases (graded by an AI, not a person), about 92–95 % of answers were fully right; the rest were incomplete or declined. A conclusion marked “not fully checked” names a figure no quote confirms. Check every fact against the cited documents before you rely on it, file it, publish it or share it.",
        "You are responsible for the files you add, for having the right to use them, and for the personal data of other people in them — including a lawful basis under the data-protection law that applies to you (for example the GDPR, the UK GDPR, India's DPDP Act or US state privacy laws).",
        "AI is used only if you turn it on. Then the case documents you allow are sent to Anthropic, the AI provider: with your own key directly, and on an AI plan through our relay, which passes it on and keeps no content. The publisher does not keep or read your documents. Recordings are transcribed on this Mac.",
        "Where AI output informs a decision about a person — legal, employment, insurance, credit, policing or similar — a qualified person must review it first. Never use it as the only basis for such a decision.",
        "You must be 18 or older. The app is provided “as is”: the publisher gives no warranty and limits liability as the Terms of Use say, as far as the law where you live allows.",
    ]

    /// The points as this device shows them: the Mac's text; on iPhone and iPad "this Mac" reads "this device".
    public static var shownPoints: [String] {
        #if os(macOS)
        points
        #else
        points.map { $0.replacingOccurrences(of: "this Mac", with: "this device") }
        #endif
    }

    public static let checkbox = "I have read and agree to the Terms of Use and the Privacy Policy"
    public static let agreeButton = "Agree and continue"
    public static let quitButton = "Quit"
}
