//
//  SampleReading.swift
//  Kalsmritikosh
//
//  2026-12-26 (found porting to iOS, true on the Mac too): in the sample archive the background reader was refused like
//  any import ("the sample case holds only its bundled documents"), so the sample's OWN bundled folder was never read
//  and the sample stayed empty. The rule is about the person's files, not the sample's.
//

import Foundation

enum SampleReading {
    /// Whether the background first read may read `url`: in the sample archive only the sample's own bundled folder;
    /// otherwise when the paid-use rule allows reading (`paidRefusal` false).
    static func mayAutoRead(_ url: URL, sampleActive: Bool, demo: URL?, paidRefusal: Bool) -> Bool {
        if sampleActive {
            guard let demo else { return false }
            return BookmarkStore.identityPath(of: url) == BookmarkStore.identityPath(of: demo)
        }
        return !paidRefusal
    }
}
