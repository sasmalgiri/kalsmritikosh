//
//  PhoneCaseBlock.swift
//  Kalsmritikosh
//
//  iOS completion instructions 2026-12-13 §7 S7 — on the Mac, inside Case tools › Exchange: open a case made on an iPhone or
//  iPad (its .kcase package), see it as it is (checked, nothing stored), and import it into this case only on request —
//  the originals kept byte for byte in a folder the person chooses, the question, people and dated events through the
//  documented exchange (CaseFileRepository.importPhoneCase, which checks the person's role in this case).
//

import SwiftUI
import UniformTypeIdentifiers
import os

struct PhoneCaseBlock: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let actor: String
    private enum Picking { case package, originals }
    @State private var picking: Picking?
    @State private var package: URL?
    @State private var passphrase = ""
    @State private var opened: [CaseTransferSummary] = []
    @State private var device = ""
    @State private var notice: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("A case from an iPhone or iPad").font(.headline)
            Text("Open the package the phone made. It is checked and shown as it is; nothing is stored until you import it.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Open a phone case…") { picking = .package }
                if package != nil {
                    SecureField("Passphrase", text: $passphrase).frame(maxWidth: 220)
                    Button("Check and show") { check() }.disabled(passphrase.isEmpty)
                }
            }
            ForEach(opened, id: \.caseID) { s in
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "\(s.title) — \(device)").font(.callout.weight(.semibold))
                    if !s.question.isEmpty { Text(verbatim: s.question).font(.callout) }
                    Text("Items: \(s.evidence.count) · Findings: \(s.findings.count) · People: \(s.people.count) · Dated events: \(s.chronology.count)").font(.caption)
                    ForEach(s.findings, id: \.id) { f in Text(verbatim: "\(f.question) — \(f.text) [\(f.decision ?? "–")]").font(.caption) }
                    Button("Import into this case…") { picking = .originals }
                    Text("You choose a folder for the originals. Each is written byte for byte, named by its SHA-256, and never overwritten.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            if let notice { Text(verbatim: notice).font(.callout).fixedSize(horizontal: false, vertical: true) }
        }
        .fileImporter(isPresented: Binding(get: { picking != nil }, set: { if !$0 { picking = nil } }), allowedContentTypes: [.folder]) { result in
            guard case .success(let url) = result else { return }
            switch picking {
            case .package: package = url; opened = []; notice = nil
            case .originals: Task { await importInto(url) }
            case nil: break
            }
            picking = nil
        }
    }

    private func check() {
        guard let package else { return }
        let scoped = package.startAccessingSecurityScopedResource()
        defer { if scoped { package.stopAccessingSecurityScopedResource() } }
        do {
            let read = try CaseFileRepository.readPhoneCases(package, passphrase: passphrase)
            opened = read.cases; device = read.device.name; notice = nil
        } catch {
            KalsmritikoshLog.ui.error("Phone case refused: \(String(describing: error), privacy: .public)")
            opened = []
            notice = String(localized: "The package could not be opened: the passphrase is wrong, or it was changed or damaged. Nothing was stored.", bundle: L10n.bundle)
        }
    }

    private func importInto(_ folder: URL) async {
        guard let package, let phoneCase = opened.first?.caseID, let file = appState.caseFiles?.file else { return }
        guard PurchaseCenter.shared.allowPaidAction("import into the case") else { return }
        let a = package.startAccessingSecurityScopedResource(), b = folder.startAccessingSecurityScopedResource()
        defer { if a { package.stopAccessingSecurityScopedResource() }; if b { folder.stopAccessingSecurityScopedResource() } }
        do {
            let r = try await file.importPhoneCase(caseID: caseID, package: package, passphrase: passphrase, phoneCaseID: phoneCase,
                                                   originalsFolder: folder, actor: actor)
            let kept = r.originals.filter { !$0.alreadyPresent }.count
            notice = String(localized: "Originals kept: \(kept) (already there: \(r.originals.count - kept)).", bundle: L10n.bundle) + " " + r.exchange.summary
        } catch PhoneCaseImportError.macLocked {
            KalsmritikoshLog.ui.error("Phone case import refused: the Mac is locked")
            notice = String(localized: "Nothing was imported: the Mac is locked, so the originals could not be written safely. Unlock the Mac and try again.",
                            bundle: L10n.bundle,
                            comment: "Importing a case from an iPhone or iPad on the Mac: the Mac's screen is locked, so the protected copies of the original files could not be written. The person unlocks the Mac and imports again.")
        } catch {
            KalsmritikoshLog.ui.error("Phone case import refused: \(String(describing: error), privacy: .public)")
            notice = String(localized: "Nothing was imported: \(error.localizedDescription)", bundle: L10n.bundle)
        }
    }
}
