//
//  PurchaseGate.swift
//  Kalsmritikosh
//
//  The subscription screen (App Store completion instructions §11) and the read-only strip.
//
//  Before anything was ever bought the subscription screen leads, but Help, the isolated sample
//  case, recovery (Settings ▸ Your data), Restore purchases and Manage subscription stay reachable
//  from it. After a trial or subscription ends the window stays usable: every case is readable,
//  exports, backups, recovery, Help and privacy controls work, and only a paid action — creating,
//  editing, analysing — opens this screen as a sheet (`PurchaseCenter.allowPaidAction`).
//
//  Prices, periods and trial eligibility come from StoreKit for this storefront and this Apple
//  account; when the store cannot be reached the screen says so and offers retry — it never shows
//  a made-up price. The disclosure follows Apple's guidance: the trial length, the price and period
//  that follow, automatic renewal, cancelling at least a day before the period ends, and where to
//  manage it. Terms and privacy are linked. Subscribing enables nothing else (not Online mode).
//

import SwiftUI

nonisolated enum PurchaseLinks {
    /// The governing English terms page.
    static let englishTerms = URL(string: "https://sasmalgiri.github.io/kalsmritikosh/terms.html")!
    /// The terms in the interface language (owner 2026-12-12: a machine translation that names the English text as governing).
    static var terms: URL { LegalNoticeText.termsPageURL() ?? englishTerms }
    static let privacy = URL(string: "https://sasmalgiri.github.io/kalsmritikosh/privacy.html")!
}

struct PurchaseGate: ViewModifier {
    @State private var store = PurchaseCenter.shared

    func body(content: Content) -> some View {
        ZStack {
            // UI run i, I-3: as a safe-area inset the strip covered the Ask composer on surfaces pinned to
            // the viewport; as a layout row below the content it takes its own space.
            // iPhone/iPad: the strip is inside each split-view column (PurchaseStripInColumn) — a row stacked below the
            // collapsed split view was drawn over the sidebar's last rows (2026-12-27).
            VStack(spacing: 0) {
                content
                #if os(macOS)
                PurchaseStatusStrip()
                #endif
            }
                .blur(radius: gatesWholeWindow ? 20 : 0)
                .allowsHitTesting(!gatesWholeWindow)
                .accessibilityHidden(gatesWholeWindow)   // UI run h: assistive tech must not drive the blurred window either
            if gatesWholeWindow {
                // UI run h, H-1: laid out freely over the split view, the screen was proposed a 5 000-pt
                // height and the card landed below the display. Pin it to the window's own size and
                // scroll inside it when the window is small (macOS 26 split-view sizing).
                GeometryReader { geo in
                    ScrollView {
                        PurchaseScreen(store: store, presentedAsSheet: false)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: geo.size.height)
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
            }
        }
        .sheet(isPresented: Binding(get: { store.paywallRequested != nil }, set: { if !$0 { store.paywallRequested = nil } })) {
            PurchaseScreen(store: store, presentedAsSheet: true)
                .platformFrame(minWidth: 560, minHeight: 520)
        }
        .alert("Sample archive", isPresented: Binding(get: { store.sampleRefusal != nil }, set: { if !$0 { store.sampleRefusal = nil } })) {
            Button("Back to my archive") { SampleArchiveMode.exit() }
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.sampleRefusal ?? "")
        }
        .task { store.start() }
    }

    /// A profile that never had access, or whose store has not answered with nothing verified cached,
    /// sees the whole-window screen (with retry); everyone else keeps the window (read-only when
    /// nothing paid stands).
    /// Pay as you go (2026-11-15): someone who bought credit packs without a subscription keeps the window (read-only
    /// for everything packs do not cover) instead of the leading screen.
    private var gatesWholeWindow: Bool {
        store.entitlement.leadsWithSubscriptionScreen && !SampleArchiveMode.isActive && !store.gateDismissedThisLaunch
            && store.payAsYouGoSignedTransaction == nil
    }

    // CS3c: the strip's sentences, complete and from the catalogue (the trial's days with plural forms).
    static func trialLine(days: Int, willRenew: Bool) -> String {
        if willRenew {
            return String(localized: "Free trial: \(days) days left. It renews automatically unless cancelled a day before it ends.", bundle: L10n.bundle)
        }
        return String(localized: "Free trial: \(days) days left. Renewal is off; nothing will be charged.", bundle: L10n.bundle)
    }

    static func readOnlyLine(_ status: String) -> String {
        String(localized: "Read-only: \(status)", bundle: L10n.bundle, comment: "The purchase strip: read-only, then why (the plan's status)")
    }

    static func notStartedLine(storeAnswered: Bool) -> String {
        if storeAnswered {
            return String(localized: "Try the sample case, read Help and look around for free. Adding your own documents and asking need a plan; Workbench starts with a 14-day free trial.", bundle: L10n.bundle)
        }
        return String(localized: "The App Store has not answered yet. You can try the sample case, read Help and look around; adding your own documents and asking wait for a plan.", bundle: L10n.bundle)
    }

}

/// The plans strip below the app: the sample's note, the trial's days, read-only, or "See plans".
struct PurchaseStatusStrip: View {
    @State private var store = PurchaseCenter.shared

    var body: some View { statusStrip }

    #if os(macOS)
    private let compactStrip = false
    #else
    /// iPhone: the strip keeps to two short lines (the full sentence is in the plans sheet). By device, never by size
    /// class (see SampleArchiveBanner).
    private var compactStrip: Bool { PlatformDevice.isPhone }
    #endif

    @ViewBuilder private var statusStrip: some View {
        if SampleArchiveMode.isActive && !store.entitlement.allowsPaidUse {
            // §6.3 — the sample is free to work on; subscribing is for the person's own documents.
            strip(icon: "graduationcap", text: String(localized: "Sample case: everything here can be tried without a subscription. Subscribe to work on your own documents.", bundle: L10n.bundle),
                  action: String(localized: "See plans", bundle: L10n.bundle)) { store.paywallRequested = "work on your own documents" }
        } else {
            entitlementStrip
        }
    }

    @ViewBuilder private var entitlementStrip: some View {
        switch store.entitlement {
        case .introductoryTrial(_, _, let willRenew):
            strip(icon: "clock", text: PurchaseGate.trialLine(days: store.entitlement.daysLeft() ?? 1, willRenew: willRenew),
                  action: String(localized: "Manage subscription", bundle: L10n.bundle)) { NSWorkspace.shared.open(PurchaseProducts.manageSubscriptionsURL) }
        case .grace:
            strip(icon: "exclamationmark.triangle", text: store.statusText, action: String(localized: "Update payment", bundle: L10n.bundle)) { NSWorkspace.shared.open(PurchaseProducts.manageSubscriptionsURL) }
        case .billingRetry, .lapsed:
            strip(icon: "lock.open", text: PurchaseGate.readOnlyLine(store.statusText), action: String(localized: "Subscribe", bundle: L10n.bundle)) { store.paywallRequested = "edit and analyse again" }
        case .notStarted where store.payAsYouGoSignedTransaction != nil, .unknown where store.payAsYouGoSignedTransaction != nil:
            strip(icon: "creditcard", text: String(localized: "Pay as you go: AI questions use your credit packs when Online AI is set to AI credits. Adding documents, editing and jobs need Workbench (14-day free trial for new subscribers).", bundle: L10n.bundle),
                  action: String(localized: "See plans", bundle: L10n.bundle)) { store.paywallRequested = "add documents, edit and run jobs" }
        case .notStarted, .unknown:
            // Love programme L1: the gentle strip, never a blocked window; "See plans" opens the plans as a sheet.
            strip(icon: "sparkles", text: PurchaseGate.notStartedLine(storeAnswered: store.entitlement != .unknown),
                  action: String(localized: "See plans", bundle: L10n.bundle)) { store.paywallRequested = "work on your own documents" }
        default:
            EmptyView()
        }
    }

    private func strip(icon: String, text: String, action: String, _ run: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).accessibilityHidden(true)   // decorative: VoiceOver read the symbol's name
            Text(text).lineLimit(compactStrip ? 3 : nil).fixedSize(horizontal: false, vertical: true)   // iPhone: three lines hold the sample sentence whole
            Spacer()
            Button(action, action: run).disabled(store.busy)
        }
        .font(compactStrip ? .caption : .callout)
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(.bar)
        .accessibilityIdentifier("purchase.strip")
    }
}

/// iPhone/iPad: the plans strip at the bottom of a split-view column, so the column's own content makes room for it.
/// On the Mac it sits below the split view (PurchaseGate) and this does nothing.
struct PurchaseStripInColumn: ViewModifier {
    var enabled = true

    func body(content: Content) -> some View {
        #if os(macOS)
        content
        #else
        // iPhone: it steps aside while the keyboard is up (it would sit on the keyboard, over the field being typed in);
        // inside the inset, so the column keeps one identity (see SampleBannerInColumn).
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            if enabled, !(PlatformDevice.isPhone && PlatformKeyboard.shared.isVisible) { PurchaseStatusStrip() }
        }
        #endif
    }
}

struct PurchaseScreen: View {
    let store: PurchaseCenter
    let presentedAsSheet: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var selected: SubscriptionPlan = .annual

    private var offer: PlanOffer? { store.offers.first { $0.plan == selected } }

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: store.entitlement.hadAccessBefore ? "lock.open" : "sparkles")
                .scaledFont(36, relativeTo: .largeTitle).foregroundStyle(.secondary)
            Text(title).font(.title2.bold()).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)   // wraps whole (cut on iPhone, 2026-12-28)
            if let reason = requestReason {
                Text(reason).font(.callout.weight(.semibold)).multilineTextAlignment(.center).frame(maxWidth: 480)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("purchase.reason")
            }
            Text(lead).multilineTextAlignment(.center).frame(maxWidth: 480).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if store.productsUnavailable || store.offers.isEmpty {
                VStack(spacing: 8) {
                    Text("The App Store did not return the plans and prices for your storefront, so none can be shown and nothing can be subscribed to yet. Nothing is charged until a plan is shown and chosen. Reading, exporting, backing up, Help and the sample case work meanwhile.")
                        .font(.callout).multilineTextAlignment(.center).frame(maxWidth: 440).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)   // GUI walk 2026-12-12: cut to "Es wird nic…" in German
                    Button("Try again") { Task { await store.loadProducts(); await store.refresh() } }.disabled(store.busy)
                }
            } else {
                plans
                if let offer {
                    Button(offer.actionTitle) { Task { await store.subscribe(offer.plan); if store.entitlement.allowsPaidUse, presentedAsSheet { dismiss() } } }
                        .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).disabled(store.busy)
                        .accessibilityIdentifier("purchase.subscribe")
                    Text(offer.disclosure).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 460)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("purchase.disclosure")
                    if offer.eligibleForTrial {
                        Link("How to cancel a trial or subscription (Apple)", destination: PurchaseProducts.cancelInstructionsURL).font(.caption)
                    }
                }
            }

            // Restore purchases and Manage subscription whole on iPhone (in one row they were cut to "Restore p…",
            // 2026-12-30): a row where it fits (the Mac, iPad), else one under the other.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 18) { purchaseLinks }
                VStack(spacing: 10) { purchaseLinks }
            }
            if store.busy { ProgressView().controlSize(.small) }
            if let m = store.message { Text(m).font(.caption).foregroundStyle(.secondary).frame(maxWidth: 440).multilineTextAlignment(.center) }

            Divider().frame(maxWidth: 480)
            // What never waits for a purchase.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) { freeActions }
                VStack(spacing: 8) { freeActions }
            }
            .buttonStyle(.bordered).controlSize(.small)
            Text(footer).font(.caption2).foregroundStyle(.tertiary).multilineTextAlignment(.center).frame(maxWidth: 460)
                .fixedSize(horizontal: false, vertical: true)
            if presentedAsSheet {
                Button("Not now") { dismiss() }.buttonStyle(.platformLink).font(.caption)
            } else {
                Button("Look around first (read-only)") { leave() }.buttonStyle(.platformLink).font(.caption)
                    .help("Use the window without a plan: everything is readable; adding documents, running jobs and asking will offer the plans again.")
                    .accessibilityIdentifier("purchase.lookAround")
            }
        }
        .padding(32)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("purchase.screen")
        .onAppear { if let first = store.offers.first(where: { $0.plan == .annual }) ?? store.offers.first { selected = first.plan } }
    }

    /// Restore, manage, terms and privacy — one row on the Mac and iPad, one under the other on iPhone.
    @ViewBuilder private var purchaseLinks: some View {
        Button("Restore purchases") { Task { await store.restore(); if store.entitlement.allowsPaidUse, presentedAsSheet { dismiss() } } }
            .buttonStyle(.platformLink).disabled(store.busy)
        Button("Manage subscription") { NSWorkspace.shared.open(PurchaseProducts.manageSubscriptionsURL) }.buttonStyle(.platformLink)
        Link("Terms", destination: PurchaseLinks.terms).font(.callout)
        Link("Privacy", destination: PurchaseLinks.privacy).font(.callout)
    }

    /// What never waits for a purchase.
    @ViewBuilder private var freeActions: some View {
        if !SampleArchiveMode.isActive {   // already in the sample: entering again only reopened it
            Button { SampleArchiveMode.enter() } label: { Label("Try a sample case", systemImage: "sparkles") }
                .help("Opens the bundled sample in its own separate library. Nothing is mixed with your documents; no purchase is needed.")
        }
        Button { leave(); SurfaceOpener.open(.guide) } label: { Label("Help", systemImage: "questionmark.circle") }
            .help("Searchable offline help, the Get started guide and the tutorial — no subscription needed.")
            .accessibilityIdentifier("purchase.help")
        Button { leave(); SurfaceOpener.open(.settings) } label: { Label("Backup & recovery", systemImage: "externaldrive") }
            .help("Settings ▸ Your data: complete backup, recovery key, export and erasure never need a subscription.")
            .accessibilityIdentifier("purchase.backup")
    }

    /// Leave the screen: a sheet is dismissed; the leading whole-window screen gives way to the
    /// read-only window for this launch (§6.11 — help and recovery are reachable before purchase).
    private func leave() {
        if presentedAsSheet { dismiss() } else { store.gateDismissedThisLaunch = true }
    }

    /// The AI plans (and the credit-pack line) are shown only when this build can reach the publisher's
    /// relay and the App Store country allows Online AI; in a blocked storefront only Workbench.
    private var visibleOffers: [PlanOffer] { PlanOffer.forSale(store.offers) }

    /// Owner decision 2026-11-15 — three choices, each with what it includes (App Review 3.1.2(c)): (1) Workbench with
    /// your own Anthropic key, (2) pay as you go — credit packs, no subscription, (3) the AI plans. Choices 2 and 3 only
    /// where AI is sold and this build has the relay.
    private var plans: some View {
        VStack(alignment: .leading, spacing: 10) {
            let workbench = visibleOffers.filter { $0.plan.tier == .workbench }
            let aiTiers = PlanTier.allCases.filter { tier in tier != .workbench && visibleOffers.contains { o in o.plan.tier == tier } }
            let numbered = PayAsYouGo.offered() || !aiTiers.isEmpty
            if !workbench.isEmpty {
                Text("\(numbered ? "1. " : "")Workbench — \(PlatformWording.device(PlanTier.workbench.includes))")
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 700, alignment: .leading)
                planRow(workbench)
            }
            if PayAsYouGo.offered() { payAsYouGo }
            if !aiTiers.isEmpty {
                Text("3. AI plans — monthly AI credits with a subscription. Credit packs bought with an AI plan are spent after the month's credits.")
                    .font(.caption.weight(.semibold)).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 700, alignment: .leading)
                ForEach(aiTiers, id: \.self) { tier in
                    Text("\(tier.name) — \(PlatformWording.device(tier.includes))")
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 700, alignment: .leading)
                    planRow(visibleOffers.filter { $0.plan.tier == tier })
                }
            }
        }
    }

    /// Choice 2 — pay as you go: the two packs at StoreKit's prices, bought right here; credits never expire.
    private var payAsYouGo: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("2. Pay as you go — " + PayAsYouGo.offerText(packPrices: store.packPrices))
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 700, alignment: .leading)
                .accessibilityIdentifier("purchase.payAsYouGo")
            PlatformButtonRow(spacing: 12) {   // iPhone: stacked, each pack's price in full
                ForEach(PurchaseProducts.creditPacks, id: \.self) { id in
                    let credits = PurchaseProducts.credits(inPack: id) ?? 0
                    Button("Buy \(credits.formatted()) credits" + (store.packPrices[id].map { " (\($0))" } ?? "")) {
                        Task { await store.buyCredits(id) }
                    }
                    .disabled(store.busy || store.packPrices[id] == nil)
                    .accessibilityIdentifier("purchase.pack.\(credits)")
                    .help("A one-time App Store purchase, no subscription. The credits never expire and stay with your Apple account: on another Mac, Restore purchases brings them back.")
                }
            }
        }
    }

    private func saving(_ o: PlanOffer) -> Int? { store.annualSavings[o.plan.tier] }

    private func planRow(_ offers: [PlanOffer]) -> some View {
        // iPhone: one card per row — two side by side cut the prices ("$39.99 per y…", 2026-12-30), and App Review asks for
        // each plan's price in full (3.1.2). The Mac and iPad keep the pair.
        PlatformButtonRow(spacing: 12) {
            ForEach(offers) { o in
                Button { selected = o.plan } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(o.plan.label).font(.headline).fixedSize(horizontal: false, vertical: true)
                            Spacer()
                            if selected == o.plan { Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint) }
                        }
                        Text("\(o.displayPrice) per \(o.plan.periodNoun)").font(.title3.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                        if o.plan.isAnnual {
                            Text("Charged once a year" + (saving(o).map { " · about \($0)% less than twelve monthly charges" } ?? ""))
                                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        } else {
                            Text("Charged every month").font(.caption).foregroundStyle(.secondary)
                        }
                        if o.plan.includesAI {
                            Text("\(o.plan.monthlyCredits.formatted()) AI credits every month · no free trial").font(.caption2).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            Text(o.eligibleForTrial ? "14-day free trial, then this price" : "No free trial on this account").font(.caption2).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(12)
                    #if os(macOS)
                    .frame(width: 210, alignment: .leading)
                    #else
                    .frame(maxWidth: .infinity, alignment: .leading)   // iPhone/iPad: the two cards share the width
                    #endif
                    .background(selected == o.plan ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected == o.plan ? Color.accentColor : .clear, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("purchase.plan.\(o.plan.rawValue)")
                .accessibilityLabel(Self.planSpoken(o))
            }
        }
    }

    /// VoiceOver: the plan, its price and period, and the trial — complete phrases (the period is a word of its own).
    static func planSpoken(_ o: PlanOffer) -> String {
        let trial = o.eligibleForTrial
        if o.plan.isAnnual {
            if trial { return String(localized: "\(o.plan.label) plan, \(o.displayPrice) per year, 14-day free trial", bundle: L10n.bundle, comment: "VoiceOver: plan name, price.") }
            return String(localized: "\(o.plan.label) plan, \(o.displayPrice) per year", bundle: L10n.bundle, comment: "VoiceOver: plan name, price.")
        }
        if trial { return String(localized: "\(o.plan.label) plan, \(o.displayPrice) per month, 14-day free trial", bundle: L10n.bundle, comment: "VoiceOver: plan name, price.") }
        return String(localized: "\(o.plan.label) plan, \(o.displayPrice) per month", bundle: L10n.bundle, comment: "VoiceOver: plan name, price.")
    }

    /// L1 — why the sheet opened, for someone who never had a plan ("A subscription is needed to add documents."): the
    /// paid step they tried, named (GUI walk 2026-12-12: the sheet opened on "Add documents…" showed only the general
    /// title and lead). Someone whose plan ended already has the step in the title ("Subscribe to add documents").
    var requestReason: String? { Self.requestReason(store.paywallRequested, entitlement: store.entitlement) }

    static func requestReason(_ what: String?, entitlement: Entitlement) -> String? {
        guard let what, !entitlement.hadAccessBefore, what != "subscribe" else { return nil }
        return PaywallWords.neededSentence(what)
    }

    private var title: String {
        if let what = store.paywallRequested, store.entitlement.hadAccessBefore { return PaywallWords.subscribeTitle(what) }
        switch store.entitlement {
        case .lapsed, .billingRetry: return String(localized: "Your work is safe and readable — subscribe to keep editing", bundle: L10n.bundle)
        default: return AIRegion.sellsAIProducts && AIIncludedRelay.isConfigured
            ? String(localized: "Investigations Made Easy — all nine professions, four ways to pay", bundle: L10n.bundle)
            : String(localized: "Investigations Made Easy — all nine professions", bundle: L10n.bundle)
        }
    }

    private var lead: String {
        switch store.entitlement {
        case .lapsed, .billingRetry:
            return String(localized: "Every case stays readable; export, complete backup, recovery, Help and privacy controls keep working. A subscription is needed only to create, edit and analyse again.", bundle: L10n.bundle)
        default:
            if AIRegion.isBlocked {
                return String(localized: "Every profession and every job is included, on your Mac. Online AI — the AI plans and your own AI key — is not available for App Store accounts in this country, so Workbench is the plan offered here. Monthly and yearly give the same access.", bundle: L10n.bundle)
            }
            return AIIncludedRelay.isConfigured && AIRegion.sellsAIProducts
                ? String(localized: "Choose Workbench for every profession and job on your Mac, with Online AI on your own Anthropic key (billed by Anthropic); AI Included or AI Pro for monthly AI credits with no AI account of your own; or Highest Precision, where every answer is read a second time by a separate AI. Or pay as you go with AI credit packs and no subscription. Monthly and yearly give the same access; change plan any time in your Apple Account — it is one subscription, never two.", bundle: L10n.bundle)
                : String(localized: "Every profession and every job is included. On-device features need no AI-provider key; optional Online AI uses your own Anthropic key and may cost extra (billed by Anthropic). Monthly and yearly plans give the same access.", bundle: L10n.bundle)
        }
    }

    private var footer: String {
        String(localized: "Payment, renewal, refunds and restore are handled by Apple through the App Store; Investigations Made Easy itself opens no connection for them and never sees your payment details. Subscribing does not turn on Online mode or send anything anywhere (choosing an AI plan asks the publisher's service only whether it is open to new subscribers). The subscription works on the Macs signed in with your Apple account; your archive is not copied between them.", bundle: L10n.bundle)
    }
}

extension View {
    func purchaseGate() -> some View { modifier(PurchaseGate()) }
}
