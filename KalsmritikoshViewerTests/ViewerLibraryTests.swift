//
//  ViewerLibraryTests.swift
//  KalsmritikoshViewerTests (iOS only — hosted by the iPhone/iPad app)
//
//  iOS completion instructions 2026-12-13, §3 and §5: the archive screen's model (`SyncLibrary`) and the privacy guard
//  on iOS, with synthetic sync folders in temporary storage, a temporary drafts root and private UserDefaults. The
//  injection points are the initialiser's drafts root, defaults and preview folder, the drafts writer and the
//  `afterBlobWrite` hook — none of them is reachable from a launch argument. Also checks the built bundle (§5 item 4).
//

#if canImport(KalsmritikoshViewer)   // the Viewer's own tests only
import CryptoKit
import Foundation
import PDFKit
import SwiftUI
import Testing
import UIKit
@testable import KalsmritikoshViewer

@Suite("iPhone/iPad archive model — P0-01, P0-02, P0-03", .serialized)
@MainActor
struct ViewerLibraryTests {

    struct Env {
        let root: URL
        let library: SyncLibrary
        let defaults: UserDefaults
    }

    static func env(_ label: String, writer: any CompanionFileWriting = ProtectedFileWriter()) throws -> Env {
        let root = try P0Fixture.temp(label)
        let defaults = try #require(UserDefaults(suiteName: "viewer-\(label)-\(UUID().uuidString)"))
        let drafts = CompanionDraftStore(root: root.appendingPathComponent("drafts"), writer: writer)
        let previews = CompanionPreviewStore(root: root.appendingPathComponent("previews"))
        return Env(root: root, library: SyncLibrary(draftRoot: drafts, defaults: defaults, previews: previews), defaults: defaults)
    }

    /// A sync folder named `name` inside its own parent (two archives can share a folder name).
    static func archive(_ env: Env, parent: String, name: String = "Archive", passphrase: String) throws -> URL {
        let url = env.root.appendingPathComponent(parent).appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        _ = try SyncStore.create(at: url, passphrase: passphrase, rounds: 1_000)
        return url
    }

    static func open(_ library: SyncLibrary, _ url: URL, _ passphrase: String) async throws {
        library.choose(url)
        await library.unlock(passphrase)
        #expect(library.isOpen, "opened \(url.lastPathComponent)")
    }

    @Test("draftIsolationAcrossArchives: offline drafts of A never appear in B (same folder name); reconnecting A shows them exactly once")
    func draftIsolationAcrossArchives() async throws {
        let e = try Self.env("iso"); defer { try? FileManager.default.removeItem(at: e.root) }
        let a = try Self.archive(e, parent: "A", passphrase: "alpha passphrase")
        let b = try Self.archive(e, parent: "B", passphrase: "bravo passphrase")
        try await Self.open(e.library, a, "alpha passphrase")
        let aID = try #require(e.library.store?.info.storeID)
        var note = CompanionDraft.note(title: "A secret title.md", text: "A secret text", editing: nil, base: nil)
        note.archiveID = aID
        #expect(e.library.keepDraft(note))
        #expect(e.library.drafts.map(\.id) == [note.id])
        // A becomes unavailable; B (same folder name) is opened.
        try await Self.open(e.library, b, "bravo passphrase")
        #expect(e.library.drafts.isEmpty, "no A title, text, scan or retry in B")
        #expect(!e.library.operations.operations.contains { $0.summary.contains("secret") })
        if case .notSaved = await e.library.saveNote(note) {} else { Issue.record("an A draft is never written into B") }
        #expect(SyncReplay.replay(try #require(e.library.store)).liveNotes.isEmpty)
        // A reconnected: exactly once.
        try await Self.open(e.library, a, "alpha passphrase")
        #expect(e.library.drafts.map(\.id) == [note.id])
    }

    @Test("switchDuringSave: suspended after the blob write, B is opened; A's batch goes to A, B has none, B's log is untouched")
    func switchDuringSave() async throws {
        let e = try Self.env("switch"); defer { try? FileManager.default.removeItem(at: e.root) }
        let a = try Self.archive(e, parent: "A", passphrase: "alpha passphrase")
        let b = try Self.archive(e, parent: "B", passphrase: "bravo passphrase")
        try await Self.open(e.library, a, "alpha passphrase")
        let aStore = try #require(e.library.store)
        var note = CompanionDraft.note(title: "Plan.md", text: "written in A", editing: nil, base: nil)
        note.archiveID = aStore.info.storeID
        let library = e.library
        library.afterBlobWrite = { try? await Self.open(library, b, "bravo passphrase"); library.afterBlobWrite = nil }
        let r = await library.saveNote(note)
        #expect(r.isWritten, "A's own work is finished in A")
        let bStore = try #require(library.store)
        #expect(bStore.info.storeID != aStore.info.storeID)
        #expect(bStore.batchNumbers(of: SyncLibrary.deviceID).isEmpty, "no B batch references A")
        #expect(SyncReplay.replay(aStore).liveNotes.map(\.name) == ["Plan.md"])
        #expect(library.operations.operations.isEmpty, "B's log never shows A's operation")
        #expect(library.drafts.isEmpty)
    }

    @Test("noteDraftWriteFailure: with the draft store unwritable and no folder, the result is 'not saved', never 'kept on device'")
    func noteDraftWriteFailure() async throws {
        let writer = ScriptedWriter()
        let e = try Self.env("notes", writer: writer); defer { try? FileManager.default.removeItem(at: e.root) }
        let a = try Self.archive(e, parent: "A", passphrase: "alpha passphrase")
        try await Self.open(e.library, a, "alpha passphrase")
        writer.failEverything(CocoaError(.fileWriteNoPermission))
        let note = CompanionDraft.note(title: "Plan.md", text: "Call the bank", editing: nil, base: nil)
        #expect(!e.library.keepDraft(note))
        e.library.disconnect(discardDrafts: false)
        if case .notSaved = await e.library.saveNote(note) {} else { Issue.record("never 'kept on device' without a recoverable draft") }
    }

    @Test("scanMiddlePageFailure (screen model): a camera page that cannot be encoded leaves the scan incomplete; Save refuses it and publishes nothing")
    func scanThroughLibrary() async throws {
        let e = try Self.env("scan"); defer { try? FileManager.default.removeItem(at: e.root) }
        let a = try Self.archive(e, parent: "A", passphrase: "alpha passphrase")
        try await Self.open(e.library, a, "alpha passphrase")
        let good = try #require(UIImage(data: try P0Fixture.page(1)))
        let broken = UIImage()          // no bitmap: cannot become a JPEG
        let staged = e.library.stageScan([good, broken, good])
        let draft = try #require(staged.draft)
        #expect(staged.completeness == .incomplete(saved: 2, expected: 3, needsAttention: [2]))
        if case .incompleteScan = await e.library.saveScan(draft) {} else { Issue.record("an incomplete scan is never saved") }
        let store = try #require(e.library.store)
        #expect(store.batchNumbers(of: SyncLibrary.deviceID).isEmpty, "nothing published")
        #expect(e.library.replacePage(2, of: draft, with: good) == .complete)
        let fixed = try #require(e.library.drafts.first { $0.id == draft.id })
        #expect(await e.library.saveScan(fixed).isWritten)
        let pdf = try #require(SyncReplay.replay(store).intake.values.first)
        #expect(PDFPageCount.of(try store.blob(pdf.sha256)) == 3)
        #expect(e.library.drafts.isEmpty, "the draft goes only after the folder holds the PDF")
    }

    @Test("scenePrivacy (unit): leaving the app covers every window scene, closes previews and locks; returning shows the lock screen until authentication succeeds")
    func scenePrivacy() async throws {
        let d = try #require(UserDefaults(suiteName: "scene-\(UUID().uuidString)"))
        let auth = ScriptedAuthenticator(.cancelled)
        let gate = ViewerAccessGate(authenticator: auth, defaults: d, protectedAtStart: false)
        let guardian = PrivacyGuard(gate: gate)
        guardian.hasSavedArchive = { true }
        let epoch = guardian.epoch
        guardian.phaseChanged(.inactive)
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.count
        #expect(guardian.coverCount == scenes, "every scene is covered (iPad windows included)")
        #expect(!gate.locked, "inactive alone (a system sheet) does not lock")
        guardian.phaseChanged(.background)
        #expect(gate.locked && guardian.epoch == epoch + 1)
        guardian.phaseChanged(.active)
        #expect(guardian.coverCount == 0 && gate.locked, "the protected tabs show the lock screen, not content")
        #expect(await gate.unlock(reason: "t") == .cancelled && gate.locked)
        auth.set(.success)
        #expect(await gate.unlock(reason: "t") == .success && !gate.locked)
    }
}

enum PDFPageCount {
    static func of(_ data: Data) -> Int { PDFDocument(data: data)?.pageCount ?? -1 }
}

@Suite("iPhone/iPad bundle (§5 item 4)")
struct ViewerBundleTests {
    @Test("the installed bundle has all 11 languages (viewer strings and permission strings), the privacy manifest, the sample, the icon and the identity")
    func bundle() throws {
        let b = Bundle.main
        #expect(b.bundleIdentifier == "ecosanskritiinnovation.KalsmritikoshViewer")
        let wanted = ["en", "de", "es", "fr", "hi", "it", "ja", "ko", "pt-BR", "zh-Hans", "zh-Hant"]
        for lang in wanted {
            let dir = try #require(b.path(forResource: lang, ofType: "lproj"), "\(lang).lproj")
            let files = try FileManager.default.contentsOfDirectory(atPath: dir)
            #expect(files.contains("Viewer.strings"), "\(lang): viewer strings")
            // English permission strings are the Info.plist values; every other language has its own.
            if lang != "en" { #expect(files.contains("InfoPlist.strings"), "\(lang): permission strings") }
        }
        #expect(b.url(forResource: "PrivacyInfo", withExtension: "xcprivacy") != nil)
        #expect(b.url(forResource: "SampleArchive", withExtension: "json") != nil)
        let icons = try #require(b.infoDictionary?["CFBundleIcons"] as? [String: Any])
        #expect(icons["CFBundlePrimaryIcon"] != nil)
        #expect(b.infoDictionary?["NSFaceIDUsageDescription"] != nil && b.infoDictionary?["NSCameraUsageDescription"] != nil)
        #expect(b.infoDictionary?["CFBundleShortVersionString"] != nil && b.infoDictionary?["CFBundleVersion"] != nil)
        #expect((b.infoDictionary?["UIDeviceFamily"] as? [Int]).map(Set.init) == [1, 2])
    }
}
#endif
