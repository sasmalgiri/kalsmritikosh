//
//  KalsmritikoshViewerApp.swift
//  KalsmritikoshViewer
//
//  Created by Shirshendu Sasmal on 15/10/26.
//  iOS gap analysis 2026-12-13: the Start tab (C10) and the privacy cover, re-lock and preview clean-up (C04) live in
//  RootView (ViewerShell.swift).
//

import SwiftUI

@main
struct KalsmritikoshViewerApp: App {
    init() {
        ViewerText.applyReleaseLanguage()   // owner 2026-12-22: English only in this release (first, before any text)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .tint(AppTheme.primary)   // app theme (owner 2026-12-20): the theme's blue is the accent (also AccentColor)
        }
    }
}
