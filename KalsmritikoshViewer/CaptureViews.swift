//
//  CaptureViews.swift
//  KalsmritikoshViewer
//
//  iOS completion instructions 2026-12-13 §7 S2 — Capture: a document scan (through the P0-01 page slots: saved only when
//  every camera page is staged; otherwise "n of m pages saved" with Scan page again or Discard), a file from Files, a
//  photo or video from the system camera, and a consented interview recorded on the device. Each asks for its permission
//  only when chosen; a refusal says where to change it. Material goes into the active case (shown at the top) or the safe
//  inbox, with the time and zone it was acquired and the person who collected it. Location is not recorded.
//

#if os(iOS) && !KALS_APP_TESTS   // the Viewer's screens; not built into the app's test bundle
import SwiftUI
import UIKit
import AVFoundation
import UniformTypeIdentifiers

struct CaptureTab: View {
    @Bindable var workspace: CaseWorkspace
    @State private var scanning = false
    @State private var rescan: ReplacePage?
    @State private var importing = false
    @State private var camera = false
    @State private var recording = false
    @State private var message: String?
    @State private var busy = false
    @State private var unfinished: [CompanionDraft] = []
    @State private var discard: CompanionDraft?

    private var drafts: CompanionDraftStore { CompanionDraftStore(root: workspace.store.scansFolder) }

    var body: some View {
        NavigationStack {
            List {
                ActiveCaseBanner(workspace: workspace)
                if workspace.actor.name.isEmpty {
                    Section { Text(ViewerText.text("capture.needName", "Add your name under Cases first; it is recorded as the collector.")).foregroundStyle(.orange) }
                }
                Section(ViewerText.text("capture.header", "Add evidence")) {
                    Button { startScan() } label: { Label(ViewerText.text("capture.scan", "Scan a document"), systemImage: "doc.viewfinder") }
                    Button { importing = true } label: { Label(ViewerText.text("capture.files", "Add from Files"), systemImage: "folder") }
                    Button { Task { await startCamera() } } label: { Label(ViewerText.text("capture.camera", "Take a photo or video"), systemImage: "camera") }
                    Button { recording = true } label: { Label(ViewerText.text("capture.interview", "Record an interview"), systemImage: "mic") }
                }
                .disabled(workspace.actor.name.isEmpty || workspace.state != .ready || busy)
                if let message { Section { Text(message).font(.callout).accessibilityIdentifier("capture.message") } }
                if !unfinished.isEmpty {
                    Section(ViewerText.text("capture.unfinished", "Unfinished scans")) {
                        ForEach(unfinished) { d in unfinishedRow(d) }
                    }
                }
                Section {
                    Text(ViewerText.text("capture.note", "What you add is kept on this device, encrypted, exactly as received. Copies made from it (a PDF of a scan) are kept apart. Location is not recorded."))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle(ViewerText.text("tab.capture", "Capture"))
        }
        .sheet(isPresented: $scanning) {
            DocumentScanner(onScan: { images in Task { await stageScan(images) } },
                            onFailure: { _ in message = ViewerText.text("capture.scan.failed", "The camera stopped before any page was kept. Nothing was saved; scan again.") })
                .ignoresSafeArea()
        }
        .sheet(item: $rescan) { r in
            DocumentScanner(onScan: { images in Task { await replace(r, images.first) } }, onFailure: { _ in })
                .ignoresSafeArea()
        }
        .sheet(isPresented: $camera) {
            CameraPicker { result in Task { await admitCamera(result) } }.ignoresSafeArea()
        }
        .sheet(isPresented: $recording) { InterviewRecorder(workspace: workspace) { message = $0 } }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.item]) { result in Task { await admitFile(result) } }
        .confirmationDialog(ViewerText.text("capture.discard.title", "Discard this scan?"), isPresented: Binding(get: { discard != nil }, set: { if !$0 { discard = nil } }),
                            titleVisibility: .visible) {
            Button(ViewerText.text("capture.discard", "Discard"), role: .destructive) {
                if let d = discard { try? drafts.remove(d.id) }
                discard = nil; loadUnfinished()
            }
        } message: { Text(ViewerText.text("capture.discard.message", "The pages kept so far are removed from this device.")) }
        .task { loadUnfinished() }
    }

    private func unfinishedRow(_ d: CompanionDraft) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(d.title).font(.callout)
            Text(ScanWords.status(d.scanCompleteness, kept: d.pages.count)).font(.caption).foregroundStyle(.orange)
            HStack {
                if case .incomplete(_, _, let pages) = d.scanCompleteness, let first = pages.first {
                    Button(ViewerText.text("scan.rescan", "Scan page again")) { rescan = ReplacePage(draft: d, ordinal: first) }
                }
                Button(ViewerText.text("capture.discard", "Discard"), role: .destructive) { discard = d }
            }
            .buttonStyle(.borderless).font(.caption)
        }
    }

    private func loadUnfinished() {
        unfinished = drafts.all().drafts.filter { $0.kind == .scan }.sorted { $0.updatedAt > $1.updatedAt }
    }

    private func startScan() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .denied, .restricted: message = ViewerText.text("capture.camera.denied", "The camera is turned off for this app. Turn it on in Settings ▸ Privacy & Security ▸ Camera.")
        default: scanning = true      // the document camera asks for permission itself the first time
        }
    }

    private func startCamera() async {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            message = ViewerText.text("capture.camera.none", "This device has no camera available."); return
        }
        var allowed = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
        if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined { allowed = await AVCaptureDevice.requestAccess(for: .video) }
        if allowed { camera = true } else {
            message = ViewerText.text("capture.camera.denied", "The camera is turned off for this app. Turn it on in Settings ▸ Privacy & Security ▸ Camera.")
        }
    }

    // MARK: Admission

    private func report(_ outcome: CaseOutcome<EvidenceRecord>) {
        switch outcome {
        case .available(let r): message = ViewerText.format("capture.saved", "“%1$@” is saved on this device.", r.title)
        case .unavailable(let u): message = CaseWords.reason(u.reason)
        }
    }

    private func admit(_ input: EvidenceInput) async {
        busy = true; defer { busy = false }
        do { report(try await workspace.store.admit(input, to: workspace.activeCaseID, as: workspace.actor)) } catch {
            message = CaseWords.reason(.interrupted)
        }
    }

    private func base(_ kind: EvidenceKind, _ title: String, origin: String, note: String, parts: [URL]) -> EvidenceInput {
        EvidenceInput(kind: kind, title: title, origin: origin, collector: workspace.actor.name, acquiredAt: Date(),
                      timeZone: TimeZone.current.identifier, rawCameraOriginal: false, captureNote: note, parts: parts)
    }

    private func admitFile(_ result: Result<URL, Error>) async {
        guard case .success(let url) = result else { message = ViewerText.text("capture.files.failed", "The file could not be opened. Nothing was saved."); return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("capture-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        do {
            try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
            let copy = temp.appendingPathComponent(url.lastPathComponent)
            try FileManager.default.copyItem(at: url, to: copy)
            await admit(base(.file, url.lastPathComponent, origin: "Files", note: "the file's bytes exactly as chosen in Files", parts: [copy]))
        } catch {
            message = ViewerText.text("capture.files.failed", "The file could not be opened. Nothing was saved.")
        }
    }

    private func admitCamera(_ result: CameraPicker.Result) async {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("capture-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        do {
            try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
            switch result {
            case .photo(let data):
                let u = temp.appendingPathComponent("photo.jpg"); try data.write(to: u)
                let title = ViewerText.format("capture.photo.title", "Photo %1$@", Date().formatted(date: .abbreviated, time: .shortened))
                await admit(base(.photo, title, origin: "camera", note: "photo as delivered by the system camera, saved as JPEG by the app; not a raw camera file", parts: [u]))
            case .video(let url):
                let u = temp.appendingPathComponent(url.lastPathComponent); try FileManager.default.copyItem(at: url, to: u)
                let title = ViewerText.format("capture.video.title", "Video %1$@", Date().formatted(date: .abbreviated, time: .shortened))
                await admit(base(.video, title, origin: "camera", note: "video as delivered by the system camera; not a raw camera file", parts: [u]))
            case .cancelled: break
            }
        } catch {
            message = CaseWords.reason(.interrupted)
        }
    }

    // MARK: Scans (P0-01)

    private func stageScan(_ images: [UIImage]) async {
        let title = ViewerText.format("capture.scan.title", "Scan %1$@", Date().formatted(date: .abbreviated, time: .shortened))
        let staged = drafts.stageScan(title: title, archiveID: nil, count: images.count) { i in
            guard let d = images[i].jpegData(compressionQuality: 0.9) else { throw CocoaError(.fileWriteUnknown) }
            return d
        }
        if let draft = staged.draft, staged.completeness.isComplete { await finishScan(draft) } else {
            message = ScanWords.notice(staged.completeness, stored: staged.draft != nil)
        }
        loadUnfinished()
    }

    private func replace(_ r: ReplacePage, _ image: UIImage?) async {
        var d = r.draft
        if let image, drafts.stagePage(ordinal: r.ordinal, in: &d, bytes: {
            guard let data = image.jpegData(compressionQuality: 0.9) else { throw CocoaError(.fileWriteUnknown) }
            return data
        }) == nil, d.scanCompleteness.isComplete {
            await finishScan(d)
        } else {
            message = ScanWords.notice(d.scanCompleteness, stored: true)
        }
        loadUnfinished()
    }

    private func finishScan(_ draft: CompanionDraft) async {
        busy = true; defer { busy = false }
        let pdf = (try? drafts.verifiedPages(of: draft)).flatMap { SyncLibrary.makePDF($0) }
        do {
            report(try await workspace.store.admitScan(draft, from: drafts, pdf: pdf, to: workspace.activeCaseID, as: workspace.actor,
                                                        collector: workspace.actor.name, acquiredAt: draft.createdAt, timeZone: TimeZone.current.identifier))
        } catch {
            message = CaseWords.reason(.interrupted)
        }
    }
}

/// The system camera for one photo or one video.
struct CameraPicker: UIViewControllerRepresentable {
    enum Result { case photo(Data), video(URL), cancelled }
    let onFinish: (Result) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = .camera
        p.mediaTypes = [UTType.image.identifier, UTType.movie.identifier]
        p.delegate = context.coordinator
        return p
    }

    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onFinish: (Result) -> Void
        init(_ f: @escaping (Result) -> Void) { onFinish = f }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let url = info[.mediaURL] as? URL { onFinish(.video(url)) }
            else if let image = info[.originalImage] as? UIImage, let data = image.jpegData(compressionQuality: 0.95) { onFinish(.photo(data)) }
            else { onFinish(.cancelled) }
            picker.dismiss(animated: true)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onFinish(.cancelled)
            picker.dismiss(animated: true)
        }
    }
}

/// A consented interview: the consent is written first; the microphone is asked for only when recording starts; an
/// interruption (a call, leaving the app) stops the recording and what was recorded is kept with its length.
struct InterviewRecorder: View {
    let workspace: CaseWorkspace
    let onDone: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var who = ""
    @State private var consent = ""
    @State private var recorder: AVAudioRecorder?
    @State private var file: URL?
    @State private var problem: String?
    @State private var elapsed: TimeInterval = 0
    @State private var stoppedAt: TimeInterval?

    var body: some View {
        NavigationStack {
            Form {
                Section(ViewerText.text("interview.who.header", "Who is interviewed")) {
                    TextField(ViewerText.text("interview.who", "Name"), text: $who)
                }
                Section {
                    TextField(ViewerText.text("interview.consent", "Their agreement, in their words"), text: $consent, axis: .vertical)
                } header: { Text(ViewerText.text("interview.consent.header", "Consent")) } footer: {
                    Text(ViewerText.text("interview.consent.footer", "Recording starts only after the agreement is written here."))
                }
                Section {
                    if recorder?.isRecording == true {
                        Button(ViewerText.text("interview.stop", "Stop")) { stop() }
                    } else if stoppedAt == nil {
                        Button(ViewerText.text("interview.start", "Start recording")) { Task { await start() } }
                            .disabled(consent.trimmingCharacters(in: .whitespaces).isEmpty || who.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    if let s = stoppedAt { Text(Duration.seconds(s).formatted(.time(pattern: .minuteSecond))) }
                    if let problem { Text(problem).foregroundStyle(.red) }
                }
            }
            .navigationTitle(ViewerText.text("capture.interview", "Record an interview"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(ViewerText.text("common.cancel", "Cancel")) { discard() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(ViewerText.text("interview.save", "Save")) { Task { await save() } }.disabled(stoppedAt == nil)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { _ in
                if recorder?.isRecording == true {
                    stop()
                    problem = ViewerText.text("interview.interrupted", "The recording was interrupted. What was recorded is kept; save it or record again.")
                }
            }
        }
    }

    private func start() async {
        guard await AVAudioApplication.requestRecordPermission() else {
            problem = ViewerText.text("interview.micDenied", "The microphone is turned off for this app. Turn it on in Settings ▸ Privacy & Security ▸ Microphone."); return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .spokenAudio)
            try session.setActive(true)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("interview-\(UUID().uuidString).m4a")
            let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1]
            let r = try AVAudioRecorder(url: url, settings: settings)
            guard r.record() else { throw CocoaError(.fileWriteUnknown) }
            recorder = r; file = url; problem = nil
        } catch {
            problem = ViewerText.text("interview.failed", "Recording could not start. Nothing was recorded.")
        }
    }

    private func stop() {
        stoppedAt = recorder?.currentTime
        recorder?.stop()
        try? AVAudioSession.sharedInstance().setActive(false)
    }

    private func discard() {
        recorder?.stop()
        if let file { try? FileManager.default.removeItem(at: file) }
        dismiss()
    }

    private func save() async {
        guard let file, let length = stoppedAt else { return }
        defer { try? FileManager.default.removeItem(at: file) }
        let title = ViewerText.format("interview.title", "Interview with %1$@", who)
        var input = EvidenceInput(kind: .audio, title: title, origin: "interview", collector: workspace.actor.name, acquiredAt: Date().addingTimeInterval(-length),
                                  timeZone: TimeZone.current.identifier, rawCameraOriginal: false,
                                  captureNote: "audio recorded by this app (AAC)", parts: [file])
        input.durationSeconds = length
        input.consent = consent
        do {
            switch try await workspace.store.admit(input, to: workspace.activeCaseID, as: workspace.actor) {
            case .available(let r): onDone(ViewerText.format("capture.saved", "“%1$@” is saved on this device.", r.title)); dismiss()
            case .unavailable(let u): problem = CaseWords.reason(u.reason)
            }
        } catch {
            problem = CaseWords.reason(.interrupted)
        }
    }
}
#endif
