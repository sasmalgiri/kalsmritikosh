//
//  SMIMEKeysSection.swift
//  Kalsmritikosh
//
//  E-mail and attachments (owner 2026-12-21: mailin's tested code, all of it) — Settings ▸ Document reading ▸ Encrypted
//  e-mail: the S/MIME keys this Mac's keychain holds (the ones encrypted e-mail is opened with, SMIMEReading) and
//  "Import key (.p12)…" (mailin SMIMEKeychainIdentities.importPKCS12). The password is typed once, used to open the
//  file and dropped — never stored; the key goes into the keychain and is only ever used there.
//

import SwiftUI
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif
import UniformTypeIdentifiers
import os

struct SMIMEKeysSection: View {
    @State private var identities: [X509Certificate] = []
    @State private var pendingFile: URL?
    @State private var password = ""
    @State private var notice: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Encrypted e-mail (S/MIME)").font(.title3.bold())
            Text("Encrypted e-mail is opened with your own key from this Mac's keychain, then read like any other message. The key stays in the keychain. Without the key, the message is kept and listed as encrypted.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if identities.isEmpty {
                Text("No e-mail keys in this Mac's keychain.").font(.callout).foregroundStyle(.secondary)
            } else {
                ForEach(identities, id: \.der) { row($0) }
            }
            HStack {
                Button("Import key (.p12)…") { choose() }
                    .help("Add your S/MIME key from a .p12 or .pfx file to this Mac's keychain")
                    .accessibilityIdentifier("settings.smime.import")
                if let notice { Text(notice).font(.caption).foregroundStyle(.secondary) }
            }
            if pendingFile != nil { passwordPrompt }
        }
        .task { await load() }
    }

    private func row(_ c: X509Certificate) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(c.commonName ?? c.emailAddresses.first ?? "—").font(.callout)
            Text(detail(c)).font(.caption2).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func detail(_ c: X509Certificate) -> String {
        let emails = c.emailAddresses.joined(separator: ", ")
        guard let until = c.notAfter else { return emails }
        let date = until.formatted(date: .abbreviated, time: .omitted)
        return until < Date()
            ? String(localized: "\(emails) · expired \(date)", bundle: L10n.bundle, comment: "S/MIME key row: e-mail addresses, then the expiry date")
            : String(localized: "\(emails) · valid until \(date)", bundle: L10n.bundle, comment: "S/MIME key row: e-mail addresses, then the expiry date")
    }

    private var passwordPrompt: some View {
        HStack {
            SecureField("Password of the key file", text: $password)
                .textFieldStyle(.roundedBorder).frame(maxWidth: 260)
                .onSubmit { importPending() }
            Button("Import") { importPending() }.keyboardShortcut(.defaultAction)
            Button("Cancel") { pendingFile = nil; password = "" }
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = ["p12", "pfx"].compactMap { UTType(filenameExtension: $0) }
        panel.allowsMultipleSelection = false
        panel.message = String(localized: "Choose your S/MIME key file (.p12 or .pfx)", bundle: L10n.bundle)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        pendingFile = url
        notice = nil
    }

    private func importPending() {
        guard let url = pendingFile else { return }
        let secret = password
        pendingFile = nil
        password = ""
        do {
            let data = try Data(contentsOf: url)
            let cert = try SMIMEReading.importPKCS12(data, password: secret)
            notice = String(localized: "Imported the key of \(cert.commonName ?? cert.emailAddresses.first ?? "—"). Encrypted e-mail for it is opened when read (read again to open messages already kept).",
                            bundle: L10n.bundle, comment: "After importing an S/MIME key; the name is the certificate's holder")
        } catch {
            KalsmritikoshLog.ingestion.notice("S/MIME: a key file was not imported: \(String(describing: error), privacy: .private)")
            notice = SMIMEReading.describe(error)
        }
        Task { await load() }
    }

    private func load() async {
        identities = await Task.detached { SMIMEReading.mailIdentities() }.value
    }
}
