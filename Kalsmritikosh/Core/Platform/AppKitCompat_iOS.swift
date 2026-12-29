//
//  AppKitCompat_iOS.swift
//  Kalsmritikosh
//
//  One universal app (owner 2026-12-26): on iPhone and iPad only, iOS stand-ins for the few AppKit names the shared
//  code uses, so the Mac code stays exactly as it is. Nothing here is compiled on the Mac.
//
//  Where iOS has no equivalent (launching another app, a folder outside the app's Documents) the stand-in logs
//  "iOS-PORT" and does nothing; each such place is listed in docs/ios-universal/PLAN.md.
//

#if !os(macOS)
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import QuickLook
import os

// MARK: - Geometry and drawing types

public typealias NSRect = CGRect
public typealias NSSize = CGSize
public typealias NSPoint = CGPoint
public typealias NSFont = UIFont
public typealias NSColor = UIColor
public typealias NSImage = UIImage
public typealias NSView = UIView

private let compatLog = Logger(subsystem: "ecosanskritiinnovation.Kalsmritikosh", category: "ios-port")

// MARK: - Hosting a platform view in SwiftUI

/// The Mac's `NSViewRepresentable`, bridged to UIKit's representable on iOS: a wrapper written with
/// `makeNSView`/`updateNSView` hosts the same view type (for example `PDFView`, which is a UIView on iOS) unchanged.
protocol NSViewRepresentable: UIViewRepresentable where UIViewType == NSViewType {
    associatedtype NSViewType: UIView
    @MainActor func makeNSView(context: Context) -> NSViewType
    @MainActor func updateNSView(_ nsView: NSViewType, context: Context)
}

extension NSViewRepresentable {
    func makeUIView(context: Context) -> NSViewType { makeNSView(context: context) }
    func updateUIView(_ uiView: NSViewType, context: Context) { updateNSView(uiView, context: context) }
}

// MARK: - Colours with Mac-only names

extension UIColor {
    static var labelColor: UIColor { .label }
    static var secondaryLabelColor: UIColor { .secondaryLabel }
    static var windowBackgroundColor: UIColor { .systemBackground }
    static var controlBackgroundColor: UIColor { .secondarySystemBackground }
}

extension Color {
    /// The Mac's `Color(nsColor:)`; on iOS the colour is a UIColor.
    init(nsColor: UIColor) { self.init(uiColor: nsColor) }
}

extension Image {
    /// The Mac's `Image(nsImage:)`; on iOS the image is a UIImage.
    init(nsImage: UIImage) { self.init(uiImage: nsImage) }
}

// MARK: - Clipboard

/// The general pasteboard, with the calls the shared code makes.
public final class NSPasteboard: @unchecked Sendable {
    public struct PasteboardType: Hashable, Sendable {
        public let rawValue: String
        public init(_ rawValue: String) { self.rawValue = rawValue }
        public static let string = PasteboardType("public.utf8-plain-text")
    }

    public static let general = NSPasteboard()

    @discardableResult public func clearContents() -> Int {
        UIPasteboard.general.items = []
        return 0
    }

    @discardableResult public func setString(_ string: String, forType type: PasteboardType) -> Bool {
        UIPasteboard.general.string = string
        return true
    }

    public func string(forType type: PasteboardType) -> String? {
        UIPasteboard.general.string
    }

    /// A secret (a recovery key, a passphrase): kept on this device only (not Universal Clipboard) and cleared after
    /// two minutes — the closest iOS match to the Mac's current-host, concealed and transient copy.
    public func copySecret(_ secret: String) {
        UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: secret]],
                                      options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)])
    }
}

extension UIImage {
    /// The Mac's `NSImage.isValid`: the image has a bitmap to draw.
    var isValid: Bool { cgImage != nil || ciImage != nil }
}

// MARK: - Opening links and files

/// The Mac's workspace on iPhone and iPad: a web or app link opens in its app; a file opens in Quick Look over the
/// current screen (iOS has no "open with the default app"); a folder, or "reveal", opens the Files app there when it
/// lies in the app's own Documents (the part Files shows), else the file is previewed.
public final class NSWorkspace: @unchecked Sendable {
    public static let shared = NSWorkspace()

    @MainActor @discardableResult public func open(_ url: URL) -> Bool {
        guard url.isFileURL else {
            Task { @MainActor in await UIApplication.shared.open(url) }
            return true
        }
        if (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
            return openInFiles(folder: url)
        }
        return FilePreview.present(url)
    }

    @MainActor public func activateFileViewerSelecting(_ urls: [URL]) {
        guard let first = urls.first else { return }
        let isFolder = (try? first.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
        if openInFiles(folder: isFolder ? first : first.deletingLastPathComponent()) { return }
        if !isFolder { _ = FilePreview.present(first) }
    }

    /// Files opens at a folder of this app's Documents through its "shareddocuments" link; any other folder is not
    /// reachable from Files by path, so false.
    @MainActor private func openInFiles(folder: URL) -> Bool {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return false }
        // /var and /private/var name the same place; compare resolved paths.
        let root = docs.resolvingSymlinksInPath().standardizedFileURL.path
        let path = folder.resolvingSymlinksInPath().standardizedFileURL.path
        guard path == root || path.hasPrefix(root + "/"),
              let encoded = path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let link = URL(string: "shareddocuments://" + encoded) else {
            compatLog.notice("iOS-PORT: a folder outside the app's Documents cannot be shown in Files")
            return false
        }
        UIApplication.shared.open(link)
        return true
    }
}

/// Quick Look over the top-most screen. The controller holds its data source weakly, so the one being shown is kept here
/// until the next preview replaces it.
@MainActor
private final class FilePreview: NSObject, QLPreviewControllerDataSource {
    private static var showing: FilePreview?
    private let url: URL

    private init(url: URL) { self.url = url }

    static func present(_ url: URL) -> Bool {
        guard QLPreviewController.canPreview(url as NSURL), let top = PlatformAlert.topViewController() else {
            compatLog.notice("iOS-PORT: this file cannot be previewed here")
            return false
        }
        let source = FilePreview(url: url)
        let controller = QLPreviewController()
        controller.dataSource = source
        showing = source
        top.present(controller, animated: true)
        return true
    }

    nonisolated func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
    nonisolated func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> any QLPreviewItem { url as NSURL }
}

// MARK: - Open and save panels, alerts (no blocking modal on iOS)

/// The result of a Mac modal panel or alert.
public struct NSModalResponse: Equatable, Sendable {
    let raw: Int
    public static let OK = NSModalResponse(raw: 1)
    public static let cancel = NSModalResponse(raw: 0)
    public static let abort = NSModalResponse(raw: -1001)
    public static let alertFirstButtonReturn = NSModalResponse(raw: 1000)
    public static let alertSecondButtonReturn = NSModalResponse(raw: 1001)
    public static let alertThirdButtonReturn = NSModalResponse(raw: 1002)
}

/// The Mac's save panel. iOS cannot block on a panel: `runModal()` reports "cancelled" and nothing is written
/// (iOS-PORT — each export gets the iOS share sheet or document exporter in P6).
public class NSSavePanel {
    public var url: URL?
    public var nameFieldStringValue = ""
    public var canCreateDirectories = false
    public var prompt = ""
    public var message = ""
    public var title = ""
    public var allowedContentTypes: [UTType] = []
    public var directoryURL: URL?
    public var treatsFilePackagesAsDirectories = false
    public var isExtensionHidden = false
    public init() {}

    @MainActor public func runModal() -> NSModalResponse {
        compatLog.notice("iOS-PORT: \(String(describing: type(of: self)), privacy: .public) has no iOS screen yet — cancelled")
        return .cancel
    }
}

/// iPhone and iPad: a save goes into the app's own Exports folder, which the Files app shows under On My iPhone (or iPad)
/// ▸ Investigations Made Easy ▸ Exports. The file name is the one the Mac panel would have suggested; an existing file
/// is never overwritten (a number is added).
final class IOSExportSavePanel: NSSavePanel {
    override init() { super.init() }

    @MainActor override func runModal() -> NSModalResponse {
        guard let folder = Self.exportsFolder() else { return .cancel }
        let suggested = nameFieldStringValue.isEmpty ? "Export" : nameFieldStringValue
        url = Self.unique(folder.appendingPathComponent(suggested))
        compatLog.info("Export saved to the app's Exports folder (Files app)")
        return .OK
    }

    static func exportsFolder() -> URL? {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        let dir = docs.appendingPathComponent("Exports", isDirectory: true)
        do { try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true) } catch { return nil }
        return dir
    }

    /// `name.ext`, else `name 2.ext`, `name 3.ext`… — the first that does not exist yet.
    static func unique(_ url: URL) -> URL {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return url }
        let ext = url.pathExtension, stem = url.deletingPathExtension().lastPathComponent, dir = url.deletingLastPathComponent()
        var n = 2
        while true {
            let name = ext.isEmpty ? "\(stem) \(n)" : "\(stem) \(n).\(ext)"
            let candidate = dir.appendingPathComponent(name)
            if !fm.fileExists(atPath: candidate.path) { return candidate }
            n += 1
        }
    }
}

/// The Mac's open panel: on iPhone and iPad the system's document picker (Files, iCloud Drive, other providers), waited
/// for as the Mac's modal panel is, so every call site keeps its Mac form. A picked folder is read in place under its
/// access, which stays open for the rest of the run (the Mac's panel grants the same); picked files are copies.
public final class NSOpenPanel: NSSavePanel {
    public var urls: [URL] = []
    public var canChooseDirectories = false
    public var canChooseFiles = true
    public var allowsMultipleSelection = false

    @MainActor override public func runModal() -> NSModalResponse {
        // The test host never waits for a person: cancelled, as the Mac's test host never shows a panel.
        guard !TestHost.isActive, let top = PlatformAlert.topViewController() else { return .cancel }
        let foldersOnly = canChooseDirectories && !canChooseFiles
        var types: [UTType] = foldersOnly ? [.folder] : (allowedContentTypes.isEmpty ? [.item] : allowedContentTypes)
        if canChooseDirectories && !foldersOnly { types.append(.folder) }
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: !canChooseDirectories)
        picker.allowsMultipleSelection = allowsMultipleSelection
        if let directoryURL { picker.directoryURL = directoryURL }
        let outcome = ModalOutcome<[URL]>()
        let delegate = PickerDelegate(outcome: outcome)
        picker.delegate = delegate
        top.present(picker, animated: true)
        ModalWait.run { outcome.value != nil }
        withExtendedLifetime(delegate) {}
        let picked = outcome.value ?? []
        guard !picked.isEmpty else { return .cancel }
        if canChooseDirectories { for url in picked { _ = url.startAccessingSecurityScopedResource() } }
        urls = picked
        url = picked.first
        return .OK
    }

    private final class PickerDelegate: NSObject, UIDocumentPickerDelegate {
        let outcome: ModalOutcome<[URL]>
        init(outcome: ModalOutcome<[URL]>) { self.outcome = outcome }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { outcome.value = urls }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { outcome.value = [] }
    }
}

/// The answer a modal screen gives, set from its button or delegate.
@MainActor
final class ModalOutcome<Value> {
    var value: Value?
    // Not optimised: Xcode 26.6's Swift 6.3.3 crashes inlining into a generic class's implicit deinit in the optimised iOS build (CI runs 52311979650, 52334705451).
    @_optimize(none)
    deinit {}
}

/// iPhone and iPad have no modal session: the main run loop runs until the screen is answered, so the Mac's synchronous
/// `runModal()` call sites keep their form (touches, drawing and main-actor work go on meanwhile).
@MainActor
enum ModalWait {
    static func run(until done: () -> Bool) {
        while !done() {
            _ = RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.05))
        }
    }
}

/// The Mac's alert: on iPhone and iPad the system's alert with the same buttons, waited for as the Mac's modal alert is.
/// A "Cancel" button is the alert's cancel action. An accessory view (Mac-only) cannot be shown, so such an alert reports
/// that no button was pressed — nothing is confirmed on the person's behalf.
public final class NSAlert {
    public enum Style: Sendable { case warning, informational, critical }
    public var messageText = ""
    public var informativeText = ""
    public var alertStyle: Style = .warning
    public var accessoryView: UIView?
    public var window: UIWindow? { nil }
    private var buttons: [String] = []
    public init() {}

    /// The Mac's alert for an error: its description, one OK button.
    public convenience init(error: any Error) {
        self.init()
        messageText = error.localizedDescription
    }

    @discardableResult public func addButton(withTitle title: String) -> UIButton {
        buttons.append(title)
        return UIButton(type: .system)
    }

    @MainActor @discardableResult public func runModal() -> NSModalResponse {
        // The test host never waits for a person: no button pressed (nothing confirmed).
        guard !TestHost.isActive, accessoryView == nil, let top = PlatformAlert.topViewController() else {
            compatLog.notice("iOS-PORT: alert \"\(self.messageText, privacy: .public)\" cannot be shown here — nothing confirmed")
            return .abort
        }
        let controller = UIAlertController(title: messageText, message: informativeText.isEmpty ? nil : informativeText,
                                           preferredStyle: .alert)
        let outcome = ModalOutcome<NSModalResponse>()
        for (index, title) in (buttons.isEmpty ? ["OK"] : buttons).enumerated() {
            let isCancel = title == "Cancel" || title == String(localized: "Cancel", bundle: L10n.bundle)
            controller.addAction(UIAlertAction(title: title, style: isCancel ? .cancel : (alertStyle == .critical && index == 0 ? .destructive : .default)) { _ in
                outcome.value = NSModalResponse(raw: 1000 + index)
            })
        }
        top.present(controller, animated: true)
        ModalWait.run { outcome.value != nil }
        return outcome.value ?? .abort
    }
}

// MARK: - Control styles that exist only on the Mac

extension PrimitiveButtonStyle where Self == BorderlessButtonStyle {
    /// The Mac's link button; borderless on iOS.
    static var platformLink: BorderlessButtonStyle { .borderless }
}

extension ToggleStyle where Self == SwitchToggleStyle {
    /// The Mac's checkbox; a switch on iOS.
    static var platformCheckbox: SwitchToggleStyle { .switch }
}

extension PickerStyle where Self == InlinePickerStyle {
    /// The Mac's radio group; an inline list on iOS.
    static var platformRadioGroup: InlinePickerStyle { .inline }
}

// MARK: - Split view

/// The Mac's resizable side-by-side split: side by side on iPad; on iPhone the panes are stacked (two panes with their
/// own minimum widths cannot sit beside each other on a phone, and that unsatisfiable layout never settled while a
/// screen slid in, 2026-12-27). Decided by the device, which never changes during a layout.
struct HSplitView<Content: View>: View {
    private let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        if PlatformDevice.isPhone {
            VStack(spacing: 0) { content }
        } else {
            HStack(spacing: 0) { content }
        }
    }
}

/// The Mac's resizable top-and-bottom split; a plain stack on iOS.
struct VSplitView<Content: View>: View {
    private let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View { VStack(spacing: 0) { content } }
}
#endif

#if os(macOS)
import SwiftUI

// The same names on the Mac resolve to the Mac's own styles, unchanged.
extension PrimitiveButtonStyle where Self == LinkButtonStyle {
    static var platformLink: LinkButtonStyle { .link }
}

extension ToggleStyle where Self == CheckboxToggleStyle {
    static var platformCheckbox: CheckboxToggleStyle { .checkbox }
}

extension PickerStyle where Self == RadioGroupPickerStyle {
    static var platformRadioGroup: RadioGroupPickerStyle { .radioGroup }
}
#endif
