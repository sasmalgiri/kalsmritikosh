//
//  LiveSystemData.swift
//  Kalsmritikosh
//
//  Make it easy R1 (owner 2026-12-06: "put all readers on") — the Messages and browser-history readers are on by default
//  for the COPIES a person adds (an extraction from a device under examination). What they never read is this Mac's own
//  live store: someone who adds their whole home folder must not have their own messages and browsing swept into a case.
//

import Darwin
import Foundation

public nonisolated enum LiveSystemData {
    /// This Mac user's real home folder (not the app's sandbox container).
    public static var realHome: String {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir { return String(cString: dir) }
        return NSHomeDirectory()
    }

    /// Where macOS and the browsers keep this user's own messages and history.
    static func liveStores(home: String) -> [String] {
        ["/Library/Messages/", "/Library/Safari/", "/Library/Application Support/Google/Chrome/",
         "/Library/Application Support/BraveSoftware/", "/Library/Application Support/Microsoft Edge/",
         "/Library/Application Support/Firefox/", "/Library/Containers/com.apple.Safari/"].map { home + $0 }
    }

    /// True when `url` is this Mac's own live Messages or browser store (never a copy placed elsewhere).
    public static func isOwnLiveStore(_ url: URL, home: String = realHome) -> Bool {
        let path = url.resolvingSymlinksInPath().standardizedFileURL.path
        return liveStores(home: home).contains { path.hasPrefix($0) }
    }

    /// The reason recorded when such a file is skipped.
    public static let skippedReason = "this is this Mac's own live Messages or browser data; the app reads copies you add from a device being examined, never this Mac's own messages or history"
}
