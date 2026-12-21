//
//  SpeechLocaleReservations.swift
//  Kalsmritikosh
//
//  Format coverage D17 (owner 2026-12-21, "fix all") — the newer on-device speech recogniser (SpeechAnalyzer) needs a
//  language model reserved per language through `AssetInventory`, and an app may hold only
//  `AssetInventory.maximumReservedLocales` reservations (five on the measured Mac). The app never released one, so after
//  five speech languages a sixth was refused ("Too many allocated locales, 5 maximum") and every recording in it fell back
//  to the older recogniser in this Mac's language. Before a new language is reserved and the app is at the limit, the
//  reservations it no longer needs are released: never a language a transcription is using right now, the Mac's own
//  languages last. Releasing only unsubscribes; macOS removes the model later, and reserving it again re-subscribes.
//

import Foundation
import os
#if canImport(Speech)
import Speech
#endif

public nonisolated enum SpeechLocaleReservations {

    /// Two locale identifiers name the same reservation when their language and region agree ("en_US" = "en-US";
    /// `reservedLocales` may return a variant of the locale reserved).
    static func same(_ a: String, _ b: String) -> Bool {
        let la = Locale.Language(identifier: a), lb = Locale.Language(identifier: b)
        return la.languageCode?.identifier == lb.languageCode?.identifier && la.region?.identifier == lb.region?.identifier
    }

    /// The reservations to release so `needed` can be reserved: none when it is already reserved or there is room;
    /// otherwise as many as must go, never one `inUse`, the ones not in `keepLast` (this Mac's languages) first.
    /// Pure; the order inside each group is the order `reserved` lists them.
    public static func toRelease(reserved: [String], needed: String, maximum: Int,
                                 inUse: [String], keepLast: [String]) -> [String] {
        guard !reserved.contains(where: { same($0, needed) }), maximum > 0, reserved.count >= maximum else { return [] }
        return Array(releaseOrder(reserved: reserved, inUse: inUse, keepLast: keepLast).prefix(reserved.count - maximum + 1))
    }

    /// Every reservation that may be released, in the order they are tried: never one `inUse`, this Mac's languages last.
    static func releaseOrder(reserved: [String], inUse: [String], keepLast: [String]) -> [String] {
        let free = reserved.filter { r in !inUse.contains { same($0, r) } }
        return free.filter { r in !keepLast.contains { same($0, r) } } + free.filter { r in keepLast.contains { same($0, r) } }
    }

    // MARK: Languages in use

    private static let using = OSAllocatedUnfairLock<[String: Int]>(initialState: [:])

    /// Run `body` with `identifier` marked in use, so a concurrent transcription never releases it.
    public static func inUse<T: Sendable>(_ identifier: String, _ body: () async throws -> T) async rethrows -> T {
        using.withLock { $0[identifier, default: 0] += 1 }
        defer {
            using.withLock { u in
                let n = (u[identifier] ?? 1) - 1
                u[identifier] = n > 0 ? n : nil
            }
        }
        return try await body()
    }

    static var languagesInUse: [String] { using.withLock { Array($0.keys) } }

    #if canImport(Speech)
    /// Make room for `locale` before it is reserved: release what `toRelease` names, logging every step.
    @available(macOS 26, iOS 26, *)
    static func makeRoom(for locale: Locale) async {
        let needed = locale.identifier(.bcp47)
        // The reserved locales themselves are released (a locale rebuilt from its identifier is not the same reservation:
        // measured 2026-12-21, release(reservedLocale: Locale(identifier: "ja-JP")) answered "not reserved").
        let reservedLocales = await AssetInventory.reservedLocales
        let reserved = reservedLocales.map { $0.identifier(.bcp47) }
        let maximum = AssetInventory.maximumReservedLocales
        KalsmritikoshLog.ingestion.info("Speech languages reserved: \(reserved.count, privacy: .public) of \(maximum, privacy: .public) (\(reserved.joined(separator: ", "), privacy: .public)); needed: \(needed, privacy: .public)")
        guard reserved.count >= maximum, !reserved.contains(where: { same($0, needed) }) else { return }
        var toFree = reserved.count - maximum + 1
        let order = releaseOrder(reserved: reserved, inUse: languagesInUse, keepLast: InterfaceLanguage.systemLanguages)
        if order.isEmpty {
            KalsmritikoshLog.ingestion.error("Speech languages: no reservation can be released for \(needed, privacy: .public) (all in use)")
        }
        // Tried in order until enough are freed (one the system will not release is passed over).
        for id in order where toFree > 0 {
            guard let reservedLocale = reservedLocales.first(where: { $0.identifier(.bcp47) == id }) else { continue }
            var done = await AssetInventory.release(reservedLocale: reservedLocale)
            if !done {
                // A variant of the locale reserved may be listed; its plain identifier is tried once.
                done = await AssetInventory.release(reservedLocale: Locale(identifier: reservedLocale.identifier))
            }
            if done {
                toFree -= 1
                KalsmritikoshLog.ingestion.info("Speech language reservation released: \(id, privacy: .public) (to make room for \(needed, privacy: .public))")
            } else {
                KalsmritikoshLog.ingestion.error("Speech language reservation \(id, privacy: .public) (\(reservedLocale.identifier, privacy: .public)) was not released (the system says it was not reserved)")
            }
        }
        if toFree > 0 {
            KalsmritikoshLog.ingestion.error("Speech languages: still at the limit for \(needed, privacy: .public); the older recogniser will read it (marked not known)")
        }
    }
    #endif
}
