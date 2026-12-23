//
//  AICredits.swift
//  Kalsmritikosh
//
//  Plans and credits (owner decisions 2026-11-04) — what the person sees about AI cost:
//   • AICreditMeter: the AI plan's credits as the relay last reported them (this month's allowance
//     used/left, credit-pack balance, the reset date, the last request's cost) — or, pay as you go
//     (owner decision 2026-11-15), the pack-only balance with no allowance — the estimate shown
//     before a large read, and the check that a request fits. The relay is the authority (it meters);
//     this only mirrors its receipts, which arrive with every reply (`kals`) and status check.
//   • OwnKeyBudget: own-key users (Workbench, or any plan with their own Anthropic key) — an estimated
//     dollar cost before a send and a monthly limit THE PERSON sets, enforced in the app from a local
//     tally of the `usage` Anthropic reports. Nothing here is sent anywhere.
//

import Foundation
import Observation
import os

@MainActor
@Observable
final class AICreditMeter {
    static let shared = AICreditMeter()

    /// The AI plan that stands (from verified StoreKit records; nil = none).
    private(set) var tier: PlanTier?
    /// The relay's last receipt (nil until the first status check or reply).
    private(set) var receipt: AIIncludedRelay.Receipt?
    private(set) var paused = false
    /// What the last request through the relay cost, and when.
    private(set) var lastCharged: Int?
    private(set) var lastChargedAt: Date?
    private(set) var updatedAt: Date?

    /// Pay as you go: no AI plan stands, and a pack bought with this Mac's AI account token is known (or the relay's
    /// receipt says `payg`). Its limits are AIPricing.payAsYouGo: pack credits only, no monthly allowance.
    private(set) var payAsYouGo = false

    /// Credits left: this month's allowance plus credit packs (nil until the relay has answered once).
    var balance: Int? { receipt?.balance }
    var limits: AIPricing.PlanLimits? { tier?.limits ?? (payAsYouGo ? AIPricing.payAsYouGo : nil) }
    /// The receipt is a pack-only account's.
    private var receiptIsPayAsYouGo: Bool { receipt?.plan == AIPricing.payAsYouGoPlanCode }

    /// Estimated credits for a request (see AIPricing.estimateCredits).
    func estimateCredits(inputTokens: Int, maxOutputTokens: Int, cachedTokens: Int = 0) -> Int {
        AIPricing.estimateCredits(inputTokens: inputTokens, maxOutputTokens: maxOutputTokens, cachedTokens: cachedTokens)
    }

    /// The line shown before a large case read: "Reading this case: about 120 credits; you have 840."
    func caseReadPrompt(credits: Int) -> String {
        let about = credits.formatted()
        guard let b = balance else {
            return String(localized: "Reading this case: about \(about) credits; your balance is shown after the first AI request this month.", bundle: L10n.bundle, comment: "Before a large case read; the argument is a formatted credit count")
        }
        let have = b.formatted()
        return String(localized: "Reading this case: about \(about) credits; you have \(have).", bundle: L10n.bundle, comment: "Before a large case read; formatted credit counts")
    }

    /// nil when a request of about `credits` may be tried; otherwise why not (said before anything is sent).
    func refusal(credits: Int, largeRead: Bool) -> String? {
        guard let l = limits else { return String(localized: "No AI plan (AI Included, AI Pro or Highest Precision) and no pay-as-you-go credits are active for this Apple account.", bundle: L10n.bundle) }
        let ceiling = largeRead ? l.caseReadCredits : l.perRequestCredits
        let needed = credits.formatted()
        if credits > ceiling {
            guard largeRead else {
                return String(localized: "This request needs about \(needed) credits, more than the \(ceiling) one request may use. Select fewer passages.", bundle: L10n.bundle, comment: "AI credit refusal; a formatted credit count and the per-request limit")
            }
            let limitText = ceiling.formatted()
            guard let planName = tier?.name else {
                return String(localized: "Reading this much at once needs about \(needed) credits, more than this plan's \(limitText)-credit limit for one read. Select fewer documents.", bundle: L10n.bundle, comment: "AI credit refusal; formatted credit counts")
            }
            if tier == .aiIncluded {
                return String(localized: "Reading this much at once needs about \(needed) credits, more than \(planName)'s \(limitText)-credit limit for one read. Select fewer documents (AI Pro reads more at once).", bundle: L10n.bundle, comment: "AI credit refusal; formatted credit count, plan name, formatted limit")
            }
            return String(localized: "Reading this much at once needs about \(needed) credits, more than \(planName)'s \(limitText)-credit limit for one read. Select fewer documents.", bundle: L10n.bundle, comment: "AI credit refusal; formatted credit count, plan name, formatted limit")
        }
        if let b = balance, credits > b {
            let have = b.formatted()
            if tier == nil && payAsYouGo {
                return String(localized: "Up to \(needed) credits are held while this runs (it usually costs far less), and you have \(have) in credit packs. Buy a credit pack in Settings ▸ Online, or use your own key.", bundle: L10n.bundle, comment: "AI credit refusal; formatted credit counts")
            }
            return String(localized: "Up to \(needed) credits are held while this runs (it usually costs far less), and you have \(have). Buy a credit pack in Settings ▸ Online, wait for the monthly reset, or use your own key.", bundle: L10n.bundle, comment: "AI credit refusal; formatted credit counts")
        }
        if paused { return String(localized: "The AI service has reached this month's capacity and is paused until the 1st. Nothing is charged meanwhile.", bundle: L10n.bundle) }
        return nil
    }

    func planChanged(_ t: PlanTier?) {
        guard t != tier else { return }
        tier = t
        // A receipt belongs to the plan it was issued for: a new plan starts without one.
        receipt = nil; lastCharged = nil; lastChargedAt = nil; updatedAt = nil
        publishTier()
    }

    /// Pay as you go known or not (from verified pack transactions). Turning it off drops a pack-only receipt.
    func payAsYouGoChanged(_ on: Bool) {
        guard on != payAsYouGo else { return }
        payAsYouGo = on
        if !on, receiptIsPayAsYouGo { receipt = nil; lastCharged = nil; lastChargedAt = nil; updatedAt = nil }
    }

    func apply(_ s: AIIncludedRelay.Status) {
        apply(s.receipt)
        paused = s.paused
    }

    func apply(_ r: AIIncludedRelay.Receipt, at: Date = Date()) {
        receipt = r
        if let t = PlanTier(relayCode: r.plan) { tier = t }
        if r.plan == AIPricing.payAsYouGoPlanCode { payAsYouGo = true }
        if let c = r.charged { lastCharged = c; lastChargedAt = at }
        updatedAt = at
        publishTier()
    }

    // MARK: The plan, readable from any actor (CaseReadLimits)

    private static let tierSnapshot = OSAllocatedUnfairLock<PlanTier?>(initialState: nil)
    /// The current verified AI plan as the shared meter knows it (StoreKit's verified entitlement, or the
    /// relay's receipt, which the relay confirmed with Apple). nil = none known.
    nonisolated static var verifiedTier: PlanTier? { tierSnapshot.withLock { $0 } }
    private func publishTier() {
        guard self === AICreditMeter.shared else { return }
        let t = tier
        Self.tierSnapshot.withLock { $0 = t }
    }

    // MARK: The local pre-check (before an AI Included / AI Pro send)

    /// A receipt older than this is not trusted for the balance or the day's use (credits can come back
    /// — a pack bought on another Mac, the allowance reset — without this Mac hearing of it).
    static let receiptFreshness: TimeInterval = 10 * 60

    /// The relay's refusal for a request that will reserve `reserved` credits, when the meter already
    /// shows it (same order and words as relay/src/index.ts `metered`: the ceiling, the day's limit, the
    /// balance); nil = send and let the relay decide (also whenever the plan or a fresh receipt is unknown).
    func localRefusal(reserved: Int, largeRead: Bool, now: Date = Date()) -> AIPlanRefusal? {
        // Pay as you go (no plan): the pack-only account's limits and receipt; no allowance month to expire.
        let packsOnly = tier == nil && payAsYouGo
        guard let plan = limits else { return nil }
        let fresh: AIIncludedRelay.Receipt? = {
            guard let r = receipt, let at = updatedAt, packsOnly ? r.plan == AIPricing.payAsYouGoPlanCode : PlanTier(relayCode: r.plan) == tier,
                  now.timeIntervalSince(at) >= 0, now.timeIntervalSince(at) < Self.receiptFreshness else { return nil }
            if let ends = r.periodEndsAt, now >= ends { return nil }        // a new allowance month has begun
            if OwnKeyBudget.monthKey(at) != OwnKeyBudget.monthKey(now) { return nil }
            return r
        }()
        // Highest Precision (owner 2026-11-30) is the top plan; AI Pro may upgrade to it (larger whole-case reads).
        let upgrade: [AIPlanRefusal.Offer] = tier == .precision || packsOnly ? [] : [.upgrade]
        let ceiling = largeRead ? (fresh.map { $0.caseReadCredits > 0 ? $0.caseReadCredits : plan.caseReadCredits } ?? plan.caseReadCredits)
                                : (fresh.map { $0.perRequestCredits > 0 ? $0.perRequestCredits : plan.perRequestCredits } ?? plan.perRequestCredits)
        if reserved > ceiling {
            return AIPlanRefusal(code: .tooCostly, message: AIPricing.tooCostlyMessage(estimate: reserved, ceiling: ceiling, large: largeRead),
                                 estimate: reserved, offers: largeRead ? upgrade : [])
        }
        guard let r = fresh else { return nil }
        if r.dailyLimit > 0, Self.sameUTCDay(updatedAt, now), r.dailyUsed + reserved > r.dailyLimit {
            return AIPlanRefusal(code: .dailyLimit, message: packsOnly ? AIPricing.dailyLimitPacksMessage(limit: r.dailyLimit) : AIPricing.dailyLimitMessage(limit: r.dailyLimit),
                                 estimate: reserved, offers: upgrade)
        }
        if reserved > r.balance {
            return AIPlanRefusal(code: .creditsUsed, message: packsOnly ? AIPricing.creditsUsedPacksMessage(estimate: reserved, balance: r.balance)
                                                                       : AIPricing.creditsUsedMessage(estimate: reserved, balance: r.balance),
                                 estimate: reserved, offers: [.buyCredits] + upgrade)
        }
        return nil
    }

    private static func sameUTCDay(_ a: Date?, _ b: Date) -> Bool {
        guard let a else { return false }
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC") ?? .current
        return c.isDate(a, inSameDayAs: b)
    }

    /// The live pre-check the Online provider runs (Seams.live): the shared meter.
    nonisolated static func liveCheck(reserved: Int, largeRead: Bool) async -> AIPlanRefusal? {
        await MainActor.run { AICreditMeter.shared.localRefusal(reserved: reserved, largeRead: largeRead) }
    }

    /// A relay reply body (any layer, any actor): its `kals` receipt, when it carries one, is shown.
    nonisolated static func recordReceipt(responseBody: Data) {
        guard let r = AIIncludedRelay.receipt(in: responseBody) else { return }
        Task { @MainActor in AICreditMeter.shared.apply(r) }
    }

    /// One summary line for the Ask and case screens.
    var summaryLine: String? {
        if tier == nil, payAsYouGo {
            guard let r = receipt else { return String(localized: "Pay as you go: your credit-pack balance is shown after the first check", bundle: L10n.bundle, comment: "AI credit meter line") }
            let packs = r.topUps.formatted()
            var parts = [String(localized: "Pay as you go: \(packs) credits left in packs", bundle: L10n.bundle, comment: "AI credit meter line; a formatted credit count")]
            if let c = lastCharged { parts.append(String(localized: "last request \(c) credits", bundle: L10n.bundle, comment: "AI credit meter, one item of a list joined with ·; the argument is the credits the last request cost")) }
            return parts.joined(separator: " · ")
        }
        guard let tier else { return nil }
        guard let r = receipt else {
            let planName = tier.name
            let monthly = (tier.limits?.monthlyCredits ?? 0).formatted()
            return String(localized: "\(planName): \(monthly) credits a month", bundle: L10n.bundle, comment: "AI credit meter line; plan name and a formatted credit count")
        }
        let left = r.allowanceLeft.formatted()
        let monthly = r.monthlyCredits.formatted()
        var parts = [String(localized: "\(left) of \(monthly) credits left this month", bundle: L10n.bundle, comment: "AI credit meter line; formatted credit counts")]
        if r.topUps > 0 {
            let packs = r.topUps.formatted()
            parts.append(String(localized: "\(packs) in packs", bundle: L10n.bundle, comment: "AI credit meter, one item of a list joined with ·; formatted credits left in credit packs"))
        }
        if let c = lastCharged { parts.append(String(localized: "last request \(c) credits", bundle: L10n.bundle, comment: "AI credit meter, one item of a list joined with ·; the argument is the credits the last request cost")) }
        return parts.joined(separator: " · ")
    }

    /// The reset date as shown ("resets 15 Dec").
    var resetText: String? {
        guard let d = receipt?.periodEndsAt else { return nil }
        let day = d.formatted(date: .abbreviated, time: .omitted)
        return String(localized: "resets \(day)", bundle: L10n.bundle, comment: "AI credit meter: when the monthly allowance resets; the argument is a date")
    }

    /// Install the case reader's hooks (CloudUsage.swift): the credit estimator. The own-key tally of a
    /// whole-case read is kept by OnlineCloudProvider.readCase itself (from the reply's `usage`, with the
    /// model actually used), exactly as `send` does — not through a hook that may not be installed.
    nonisolated static func installHooks() {
        CloudUsageMeter.install(creditEstimator: { input, maxOut, cached in
            AIPricing.estimateCredits(inputTokens: input, maxOutputTokens: maxOut, cachedTokens: cached)
        })
    }
}

/// Own key: the person's monthly limit and the local tally of what Anthropic reported (UTC calendar month).
nonisolated enum OwnKeyBudget {
    /// The send refused because the person's own monthly limit is reached.
    struct LimitReached: LocalizedError, Equatable {
        let reason: String
        var errorDescription: String? { reason }
    }
    static let limitKey = "kalsmritikosh.online.ownKeyMonthlyLimitUSD"
    static let tallyPrefix = "kalsmritikosh.online.ownKeySpendUSD."
    private static let lock = OSAllocatedUnfairLock()

    static var defaults: UserDefaults { AppDefaults.store }

    static func monthKey(_ d: Date) -> String {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC") ?? .current
        let p = c.dateComponents([.year, .month], from: d)
        return String(format: "%04d-%02d", p.year ?? 0, p.month ?? 0)
    }

    /// The person's monthly limit in US dollars (nil = no limit).
    static var monthlyLimitUSD: Double? {
        get { (defaults.object(forKey: limitKey) as? Double).flatMap { $0 > 0 ? $0 : nil } }
        set {
            if let v = newValue, v > 0 { defaults.set(v, forKey: limitKey) } else { defaults.removeObject(forKey: limitKey) }
        }
    }

    /// What Anthropic's replies this month add up to (estimated from their `usage`, at published prices).
    static func spentUSD(now: Date = Date()) -> Double {
        defaults.double(forKey: tallyPrefix + monthKey(now))
    }

    static func add(usd: Double, at: Date = Date()) {
        guard usd > 0 else { return }
        lock.withLock {
            let k = tallyPrefix + monthKey(at)
            defaults.set(defaults.double(forKey: k) + usd, forKey: k)
        }
    }

    /// Add one reply's usage (Anthropic `usage` object) to this month's tally.
    /// Unified path AI-39 (owner 2026-11-22, round 2) — not tested yet: `batch` counts the reply at the model's batch
    /// price (its rate × `AIPricing.Rates.batch`).
    static func record(usage: [String: Any], model: String, batch: Bool = false, at: Date = Date()) {
        guard let v = AIPricing.actualUSD(model: model, usage: usage) else { return }
        add(usd: batch ? v * (AIPricing.rates[model]?.batch ?? 1) : v, at: at)
    }

    /// Add one reply (its raw body) to the tally — at the rates of the model that answered (a server-side fallback,
    /// e.g. Opus 5 for Opus 5.5, is dearer), as the relay charges. Price check against Anthropic's usage export
    /// (owner, 2026-12-23): the requested model's rates under-counted a fallback's replies.
    static func record(responseBody: Data, model: String, batch: Bool = false, at: Date = Date()) {
        guard let root = (try? JSONSerialization.jsonObject(with: responseBody)) as? [String: Any],
              let usage = root["usage"] as? [String: Any] else { return }
        let served = (root["model"] as? String).flatMap { AIPricing.rates[$0] != nil ? $0 : nil }
        record(usage: usage, model: served ?? model, batch: batch, at: at)
    }

    /// nil when a send may go; otherwise the clear reason it may not: the monthly limit is reached, or
    /// this request's worst-case cost (`estimateUSD`, AIPricing.worstCaseUSD) would take the month past it.
    static func refusal(estimateUSD: Double = 0, now: Date = Date()) -> String? {
        refusal(estimateUSD: estimateUSD, limit: monthlyLimitUSD, spent: spentUSD(now: now))
    }

    /// The rule itself, for a given limit and month's tally.
    static func refusal(estimateUSD: Double, limit: Double?, spent: Double) -> String? {
        guard let limit else { return nil }
        if spent >= limit {
            let limitText = AIPricing.formatUSD(limit)
            let spentText = AIPricing.formatUSD(spent)
            return String(localized: "Not sent: your monthly limit for your own AI key (\(limitText)) is reached — about \(spentText) used this month (estimated from Anthropic's replies). Raise the limit in Settings ▸ Online, or wait for the new month.", bundle: L10n.bundle, comment: "Own-key spending limit refusal; amounts in dollars")
        }
        guard estimateUSD > 0, spent + estimateUSD > limit else { return nil }
        let costText = AIPricing.formatUSD(estimateUSD)
        let limitText = AIPricing.formatUSD(limit)
        let spentText = AIPricing.formatUSD(spent)
        return String(localized: "Not sent: this request could cost up to \(costText), which would go past your monthly limit for your own AI key (\(limitText)) — about \(spentText) used this month (estimated from Anthropic's replies). Raise the limit in Settings ▸ Online, or wait for the new month.", bundle: L10n.bundle, comment: "Own-key spending limit refusal; amounts in dollars")
    }

    /// The line shown before an own-key send ("Estimated cost: up to $0.42 on your Anthropic account").
    static func estimateLine(model: String, inputTokens: Int, maxOutputTokens: Int, cachedTokens: Int = 0) -> String? {
        guard let usd = AIPricing.estimateUSD(model: model, inputTokens: inputTokens, maxOutputTokens: maxOutputTokens, cachedTokens: cachedTokens) else { return nil }
        let costText = AIPricing.formatUSD(usd)
        let estimate = String(localized: "Estimated cost: up to \(costText) on your Anthropic account (list prices; usually less).", bundle: L10n.bundle, comment: "Before an own-key send; a dollar amount")
        guard let limit = monthlyLimitUSD else { return estimate }
        let spentText = AIPricing.formatUSD(spentUSD())
        let limitText = AIPricing.formatUSD(limit)
        let month = String(localized: "This month: about \(spentText) of your \(limitText) limit.", bundle: L10n.bundle, comment: "Before an own-key send; dollar amounts")
        return estimate + " " + month
    }
}
