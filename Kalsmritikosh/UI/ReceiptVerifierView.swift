//
//  ReceiptVerifierView.swift
//  Kalsmritikosh
//
//  The other half of verifiable receipts: open a receipt .json exported by
//  Kalsmritikosh (on any machine) and re-check its hash chain. Fully offline.
//
//  Honest scope (conformance roadmap 1.0.x-B): the chain is UNKEYED SHA-256, so
//  a pass proves internal consistency — the entries match the seal — NOT origin
//  or authorship: anyone who edits a receipt can recompute a valid chain. The
//  wording below claims exactly that and no more. Signed conformance seals
//  (ConformanceSeal, ECDSA P-256) carry the authenticity claim instead.
//

import SwiftUI
import UniformTypeIdentifiers
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

public struct ReceiptVerifierView: View {
    @State private var receipt: SealedReceipt?
    @State private var isValid: Bool?
    @State private var filename: String?
    @State private var parseError = false
    @State private var showOpen = false
    @State private var signature: ReceiptSignatureCheck?

    public init() {}

    public var body: some View {
        // Candidate UI run (2026-11-02): this screen drew BLANK — on macOS 26 the split-view detail
        // proposes a pathological size to non-scroll content, the wrapped text's minimum height grew
        // the whole split view (3 578 pt) and the window showed only its middle. Pinned to the real
        // viewport (as Ask is), the content's size can no longer drive the container's.
        GeometryReader { viewport in
            VStack(alignment: .leading, spacing: 14) {
                Text("Verify a receipt")
                    .font(.title3.bold())
                Text("Open a receipt \u{2019}.json\u{2019} exported by Investigations Made Easy — from this Mac or anyone else\u{2019}s. We recompute its hash chain and tell you whether the entries are internally consistent with the seal. This detects accidental corruption and casual edits; it does not prove who produced the receipt. No internet needed.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    parseError = false
                    showOpen = true
                } label: {
                    Label("Open receipt…", systemImage: "doc.badge.plus")
                }
                .buttonStyle(.borderedProminent)
                .fileImporter(isPresented: $showOpen,
                              allowedContentTypes: [.json],
                              allowsMultipleSelection: false) { result in
                    if case .success(let urls) = result, let url = urls.first { openReceipt(url) }
                }

                if parseError {
                    Label("That file isn\u{2019}t an Investigations Made Easy receipt.", systemImage: "xmark.octagon")
                        .foregroundStyle(.orange)
                }

                if let receipt, let isValid {
                    resultBanner(isValid: isValid, receipt: receipt)
                    signatureRow
                    entryList(receipt)
                }
                Spacer()
            }
            .padding(16)
            .frame(width: viewport.size.width, height: viewport.size.height, alignment: .topLeading)
        }
        .navigationTitle("Verify Receipt")
    }

    private func resultBanner(isValid: Bool, receipt: SealedReceipt) -> some View {
        HStack(spacing: 12) {
            Image(systemName: isValid ? "checkmark.seal.fill" : "xmark.seal.fill")
                .scaledFont(30, relativeTo: .largeTitle)
                .foregroundStyle(isValid ? .green : .red)
            VStack(alignment: .leading, spacing: 2) {
                Text(isValid ? "Integrity check passed — hash chain is internally consistent"
                             : "Integrity check FAILED — the chain does not match the seal")
                    .font(.headline)
                    .foregroundStyle(isValid ? .green : .red)
                Text(receipt.title).font(.caption).foregroundStyle(.secondary)
                if let filename { Text(filename).font(.caption2).foregroundStyle(.tertiary) }
                Text("Seal: \(receipt.seal.prefix(24))…").font(.caption2.monospaced()).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background((isValid ? Color.green : Color.red).opacity(0.08),
                    in: RoundedRectangle(cornerRadius: 12))
    }

    /// W1-3 — who signed it, when the receipt carries a signature.
    @ViewBuilder
    private var signatureRow: some View {
        switch signature {
        case .unsigned?:
            Label("Not signed — it shows the entries are consistent, not who produced them.",
                  systemImage: "signature")
                .font(.caption).foregroundStyle(.secondary)
        case .valid(let fingerprint, let store, let signedAt)?:
            Label("Signed by key \(fingerprint) (\(store == "secure-enclave" ? "Secure Enclave" : "Keychain")) on \(signedAt). Any change to the receipt, or a different signer, would fail this check.",
                  systemImage: "checkmark.seal")
                .font(.caption).foregroundStyle(.green)
                .fixedSize(horizontal: false, vertical: true)
        case .invalid?:
            Label("Signature FAILED — the receipt was changed after signing, or the signature is not genuine.",
                  systemImage: "xmark.seal")
                .font(.caption.weight(.semibold)).foregroundStyle(.red)
        case nil:
            EmptyView()
        }
    }

    private func entryList(_ receipt: SealedReceipt) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(receipt.entries.count) claims")
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            List(receipt.entries) { e in
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(e.index + 1). \(e.claim)").font(.callout.weight(.medium))
                    Text(e.source).font(.caption2).foregroundStyle(.secondary)
                    Text(e.passage).font(.caption).foregroundStyle(.secondary)
                        .lineLimit(3).textSelection(.enabled)
                    Text("passage sha256: \(e.passageHash.prefix(24))…")
                        .font(.caption2.monospaced()).foregroundStyle(.tertiary)
                }
                .padding(.vertical, 3)
            }
            .listStyle(.inset)
        }
    }

    private func openReceipt(_ url: URL) {
        // .fileImporter hands back a security-scoped URL — start access to read it.
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            receipt = nil; isValid = nil; filename = nil; parseError = true
            return
        }
        guard let parsed = VerifiableReceipt.parse(data) else {
            receipt = nil; isValid = nil; filename = nil; parseError = true
            return
        }
        receipt = parsed
        isValid = VerifiableReceipt.verify(parsed)
        signature = ReceiptSigner.check(data)
        filename = url.lastPathComponent
    }
}
