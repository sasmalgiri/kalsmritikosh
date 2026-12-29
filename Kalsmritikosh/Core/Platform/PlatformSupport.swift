//
//  PlatformSupport.swift
//  Kalsmritikosh
//
//  One universal app (owner 2026-12-26): the few system services that differ between the Mac and iPhone/iPad, each
//  with the Mac's existing behaviour unchanged and an iOS counterpart. Call sites use these instead of AppKit types.
//

import Foundation
import SwiftUI
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
public typealias PlatformFont = NSFont
public typealias PlatformImage = NSImage
#else
import UIKit
public typealias PlatformFont = UIFont
public typealias PlatformImage = UIImage
#endif

extension PlatformFont {
    /// Whether the font is bold (AppKit's font manager on the Mac, the symbolic traits on iOS).
    nonisolated var isBoldTrait: Bool {
        #if os(macOS)
        NSFontManager.shared.traits(of: self).contains(.boldFontMask)
        #else
        fontDescriptor.symbolicTraits.contains(.traitBold)
        #endif
    }

    /// Whether the font is italic.
    nonisolated var isItalicTrait: Bool {
        #if os(macOS)
        NSFontManager.shared.traits(of: self).contains(.italicFontMask)
        #else
        fontDescriptor.symbolicTraits.contains(.traitItalic)
        #endif
    }
}

extension PlatformImage {
    /// The image's bitmap, on either platform.
    nonisolated var platformCGImage: CGImage? {
        #if os(macOS)
        cgImage(forProposedRect: nil, context: nil, hints: nil)
        #else
        cgImage
        #endif
    }
}

enum PlatformImageCodec {
    /// JPEG bytes of a bitmap: AppKit's encoder on the Mac (as before), ImageIO on iOS.
    nonisolated static func jpeg(_ cg: CGImage, quality: Double) -> Data? {
        #if os(macOS)
        NSBitmapImageRep(cgImage: cg).representation(using: .jpeg, properties: [.compressionFactor: quality])
        #else
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, cg, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(dest) ? out as Data : nil
        #endif
    }
}

/// A list beside its detail: side by side on the Mac (exactly `HStack(spacing: 0)`) and iPad; on iPhone the list above
/// the detail — beside a 300 pt list a phone's detail had about 100 pt (Workspaces, 2026-12-27).
struct PlatformPanes<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        #if os(macOS)
        HStack(spacing: 0) { content() }
        #else
        if PlatformDevice.isPhone {
            VStack(spacing: 0) { content() }
        } else {
            HStack(spacing: 0) { content() }
        }
        #endif
    }
}

/// A row of buttons: exactly `HStack(spacing:)` on the Mac and iPad; on iPhone one under the other — five backup buttons
/// in one row were squeezed to 60 pt columns, a few letters a line (2026-12-27).
struct PlatformButtonRow<Content: View>: View {
    var alignment: VerticalAlignment = .center
    var spacing: CGFloat? = nil
    @ViewBuilder let content: () -> Content

    var body: some View {
        #if os(macOS)
        HStack(alignment: alignment, spacing: spacing) { content() }
        #else
        if PlatformDevice.isPhone {
            // Its own height: a Spacer in the row stretched the column (170 pt empty on the case screen, 2026-12-28).
            VStack(alignment: .leading, spacing: 10) { content() }
                .fixedSize(horizontal: false, vertical: true)
        } else {
            HStack(alignment: alignment, spacing: spacing) { content() }
        }
        #endif
    }
}

/// Words that name the Mac, for text that is not in a string catalogue (whose "mac"/"other" variations do the same, see
/// scripts/l10n/l10n.py DEVICE_RULES): unchanged on the Mac; "this device" and so on on iPhone/iPad.
/// The system's name in receipts, reports and messages: "macOS" on the Mac, "iOS" on iPhone and iPad.
enum PlatformOS {
    nonisolated static var name: String {
        #if os(macOS)
        "macOS"
        #else
        "iOS"
        #endif
    }
}

enum PlatformWording {
    /// The Mac's words for the device, its file browser and its gestures, and what iPhone and iPad say instead. The same
    /// rules as DEVICE_RULES in scripts/l10n/l10n.py (which gives the catalogue's strings their `other` device form);
    /// keep the two lists alike. Most specific first.
    nonisolated static let rules: [(pattern: String, replacement: String)] = [
        (#"\bTouch ID or your Mac password\b"#, "Face ID, Touch ID or the device passcode"),
        (#"\bwhen the Mac sleeps or the screen locks\b"#, "when the screen locks"),
        (#"\bthe Mac's start-up disk\b"#, "the device's storage"),
        (#"\bwhen macOS allows it\b"#, "when the system allows it"),
        (#"\bmacOS hands\b"#, "The system hands"),
        (#"\bthe Macs signed in\b"#, "the devices signed in"),
        (#"\bthe team's Macs\b"#, "the team's devices"),
        (#"\bseveral Macs\b"#, "several devices"),
        (#"\bThe app relaunches\b"#, "The app switches to it"),
        (#"\bFinder tags\b"#, "tags"),
        (#"\bthe Finder\b"#, "the Files app"),
        (#"\bFinder\b"#, "Files"),
        (#"\bRight-click\b"#, "Touch and hold"),
        (#"\bright-click\b"#, "touch and hold"),
        (#"\bControl-click\b"#, "Touch and hold"),
        (#"\bcontrol-click\b"#, "touch and hold"),
        (#"\bthis Mac\b"#, "this device"),
        (#"\bThis Mac\b"#, "This device"),
        (#"\byour Mac\b"#, "your device"),
        (#"\bYour Mac\b"#, "Your device"),
        (#"\bmy Mac\b"#, "my device"),
        (#"\bEach Mac\b"#, "Each device"),
        (#"\ba Mac that\b"#, "a device that"),
        (#"\bthe Mac's\b"#, "the device's"),
        (#"\bThe Mac's\b"#, "The device's"),
        (#"\banother Mac\b"#, "another device"),
        (#"\bAnother Mac\b"#, "Another device"),
        (#"\ba new Mac\b"#, "a new device"),
        (#"\bthe new Mac\b"#, "the new device"),
        (#"\bthe old Mac\b"#, "the old device"),
        (#"\bThe old Mac\b"#, "The old device"),
    ]

    nonisolated static func device(_ text: String) -> String {
        #if os(macOS)
        text
        #else
        var out = text
        for rule in rules {
            out = out.replacingOccurrences(of: rule.pattern, with: rule.replacement, options: .regularExpression)
        }
        // iPhone has no keyboard shortcuts to offer: a shortcut in brackets ("(⌘?)", "(⌃⌘R)") is left out there.
        if Thread.isMainThread, MainActor.assumeIsolated({ PlatformDevice.isPhone }) {
            out = out.replacingOccurrences(of: #" ?\([⌃⌥⇧⌘]+[^()\s]{1,3}\)"#, with: "", options: .regularExpression)
        }
        return out
        #endif
    }
}

extension View {
    /// A row of small labelled buttons: unchanged on the Mac and iPad; on iPhone icons only (their names stay for
    /// VoiceOver) — with their words a search result's actions wrapped to four lines (2026-12-27).
    @ViewBuilder
    func phoneIconOnlyLabels() -> some View {
        #if os(macOS)
        self
        #else
        if PlatformDevice.isPhone { labelStyle(PhoneTapIconLabelStyle()) } else { self }
        #endif
    }

    /// The list's width in `PlatformPanes`: fixed on the Mac and iPad; on iPhone the full width and at most `phoneHeight`,
    /// so the detail keeps the rest of the screen.
    @ViewBuilder
    func platformPaneWidth(_ width: CGFloat, phoneHeight: CGFloat = 260) -> some View {
        #if os(macOS)
        frame(width: width)
        #else
        if PlatformDevice.isPhone {
            frame(maxWidth: .infinity).frame(height: phoneHeight)
        } else {
            frame(width: width)
        }
        #endif
    }
}

#if !os(macOS)
/// iPhone: a button's icon alone, at body size in a 36 pt square that takes the tap (a caption icon was 14 pt, 2026-12-27).
struct PhoneTapIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        // The system's icon-only label, so VoiceOver still reads the button's name.
        Label(configuration)
            .labelStyle(.iconOnly)
            .font(.body)
            .frame(minWidth: 36, minHeight: 36)
            .contentShape(Rectangle())
    }
}
#endif

/// Whether the on-screen keyboard is up (iPhone/iPad; never on the Mac). An iPhone with the keyboard up has about
/// 480 pt left, so the app's own rows above a screen (sample banner, header search) step aside while it is up — with
/// them, Ask's question box was squeezed to 4 pt (2026-12-27).
@MainActor @Observable
final class PlatformKeyboard {
    static let shared = PlatformKeyboard()
    private(set) var isVisible = false

    private init() {
        #if !os(macOS)
        let center = NotificationCenter.default
        center.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { PlatformKeyboard.shared.isVisible = true }
        }
        center.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { PlatformKeyboard.shared.isVisible = false }
        }
        #endif
    }
}

/// Who is acting, for records and prefilled "prepared by" fields: the Mac account's full name (as before, exactly
/// `NSFullUserName()`); iPhone and iPad have no account name, so the person's own name from Settings, else
/// "Owner of this iPhone or iPad" (2026-12-29: records that need a name were refused there).
enum PlatformAccount {
    nonisolated static var fullName: String {
        #if os(macOS)
        NSFullUserName()
        #else
        InvestigatorProfile.name
        #endif
    }
}

enum PlatformDevice {
    /// True on an iPhone (fixed for the life of the app — unlike a size class, it never changes during a layout).
    @MainActor static var isPhone: Bool {
        #if os(macOS)
        false
        #else
        UIDevice.current.userInterfaceIdiom == .phone
        #endif
    }

    /// A name for this device in packages and receipts: the Mac's own name (as before); on iPhone and iPad the device
    /// kind, because iOS gives apps the person's device name only with a special entitlement.
    nonisolated static var name: String {
        #if os(macOS)
        Host.current().localizedName ?? "Mac"
        #else
        ProcessInfo.processInfo.isiOSAppOnMac ? "Mac" : "iPhone or iPad"
        #endif
    }
}

enum PlatformAlert {
    /// A plain warning with an OK button: a modal alert on the Mac (as before), an alert over the front screen on iOS.
    @MainActor static func show(title: String, message: String) {
        #if os(macOS)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.runModal()
        #else
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        topViewController()?.present(alert, animated: true)
        #endif
    }

    #if !os(macOS)
    /// The view controller at the front of the active window, where an alert can be shown.
    @MainActor static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap(\.windows).first { $0.isKeyWindow } ?? scenes.first?.windows.first
        var top = window?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }
    #endif
}

// MARK: - Saved access to folders the person chose

extension URL.BookmarkCreationOptions {
    /// The Mac's security-scoped bookmark; on iOS a plain bookmark (a URL picked in Files keeps its access implicitly).
    nonisolated static var securityScoped: Self {
        #if os(macOS)
        .withSecurityScope
        #else
        []
        #endif
    }

    /// Read-only security scope on the Mac; nothing extra on iOS.
    nonisolated static var securityScopedReadOnlyAccess: Self {
        #if os(macOS)
        .securityScopeAllowOnlyReadAccess
        #else
        []
        #endif
    }
}

extension URL.BookmarkResolutionOptions {
    /// Resolve with the Mac's security scope; on iOS a plain resolution.
    nonisolated static var securityScoped: Self {
        #if os(macOS)
        .withSecurityScope
        #else
        []
        #endif
    }
}

// MARK: - App lifecycle

enum PlatformLifecycle {
    /// Posted when the app comes to the front (NSApplication on the Mac, UIApplication on iOS).
    nonisolated static var didBecomeActive: Notification.Name {
        #if os(macOS)
        NSApplication.didBecomeActiveNotification
        #else
        UIApplication.didBecomeActiveNotification
        #endif
    }

    /// Posted when the app stops being the front app (losing focus on the Mac; resigning active on iOS).
    nonisolated static var willLoseFocus: Notification.Name {
        #if os(macOS)
        NSApplication.didResignActiveNotification
        #else
        UIApplication.willResignActiveNotification
        #endif
    }

    /// The moments when pending work must be written: losing focus or quitting on the Mac; resigning active, going to
    /// the background or being terminated on iOS (an iOS app is suspended, not asked to quit).
    nonisolated static var saveMoments: [Notification.Name] {
        #if os(macOS)
        [NSApplication.didResignActiveNotification, NSApplication.willTerminateNotification]
        #else
        [UIApplication.willResignActiveNotification, UIApplication.didEnterBackgroundNotification, UIApplication.willTerminateNotification]
        #endif
    }
}

// MARK: - Keyboard

enum PlatformInput {
    /// Whether ⌘ is held during a click (the Mac's multi-select). iOS has no global key state: false (iOS gets its own
    /// multi-select control).
    @MainActor static var commandKeyHeld: Bool {
        #if os(macOS)
        NSEvent.modifierFlags.contains(.command)
        #else
        false
        #endif
    }
}

// MARK: - Window-sized frames

extension View {
    /// The Mac's window and sheet sizes, unchanged on the Mac. On iPhone and iPad the screen sets the size, so the
    /// minimum and ideal sizes are dropped (a 1,040-point minimum would push content off an iPhone); maximums are kept.
    @ViewBuilder
    func platformFrame(minWidth: CGFloat? = nil, idealWidth: CGFloat? = nil, maxWidth: CGFloat? = nil,
                       minHeight: CGFloat? = nil, idealHeight: CGFloat? = nil, maxHeight: CGFloat? = nil,
                       alignment: Alignment = .center) -> some View {
        #if os(macOS)
        frame(minWidth: minWidth, idealWidth: idealWidth, maxWidth: maxWidth,
              minHeight: minHeight, idealHeight: idealHeight, maxHeight: maxHeight, alignment: alignment)
        #else
        frame(maxWidth: maxWidth, maxHeight: maxHeight, alignment: alignment)
        #endif
    }

    /// A Mac sheet's fixed size, unchanged on the Mac; on iPhone and iPad the sheet fills what the screen gives it.
    @ViewBuilder
    func platformFrame(width: CGFloat?, height: CGFloat? = nil, alignment: Alignment = .center) -> some View {
        #if os(macOS)
        frame(width: width, height: height, alignment: alignment)
        #else
        frame(maxWidth: .infinity, maxHeight: height == nil ? nil : .infinity, alignment: alignment)
        #endif
    }
}

// MARK: - Saving a file the person exports

enum PlatformExportPlace {
    /// Where an export went, said after it (iPhone and iPad: no save panel is shown, so the person is told); empty on the Mac,
    /// where the person chose the place in the save panel.
    @MainActor static var sentence: String {
        #if os(macOS)
        ""
        #else
        " In the Files app: On My \(PlatformDevice.isPhone ? "iPhone" : "iPad") ▸ Investigations Made Easy ▸ Exports."
        #endif
    }
}

extension NSSavePanel {
    /// The panel an export asks for: the Mac's own save panel (unchanged); on iPhone and iPad one that saves into the
    /// app's Exports folder, which the Files app shows.
    @MainActor static func makeForSaving() -> NSSavePanel {
        #if os(macOS)
        NSSavePanel()
        #else
        IOSExportSavePanel()
        #endif
    }
}
