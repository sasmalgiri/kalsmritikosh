//
//  CaseReadConsentSheet.swift
//  Kalsmritikosh
//
//  Plan A — the once-per-case AI permission sheet (see CaseReadConsent).
//

import SwiftUI

struct CaseReadConsentSheet: View {
    let request: CaseReadConsentRequest
    @State private var consent = CaseReadConsent.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Let the AI read this case?", systemImage: "doc.text.magnifyingglass").font(.title3.bold())
            // Test phase T1 (owner 2026-11-22, unified path AI-17 / AI-18 / PERF-18): every case question sends every document
            // below, with what the app extracted from them; a large case goes in parts. The old "most related passages"
            // wording no longer described what is sent.
            Text(request.readsWhole
                 ? "To answer questions about this case, its documents below, together with what the app extracted from them, are sent to \(request.provider), which reads them and answers. Every statement it makes is checked against the documents before you see it. You are asked once for this case, and again only if its documents change."
                 : "This case is larger than one AI read, so for each question it is sent in parts: every document below goes to \(request.provider), part by part, each part together with what the app extracted from the documents. Every statement it makes is checked against the documents before you see it. You are asked once for this case, and again only if its documents change.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            // Owner decision 2026-11-30 — the second AI check and the page images are part of reading this case; say so.
            Text(Self.checksNote(full: PrecisionChecks.level == .full))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("caseConsent.checksNote")
            // LS1 — the recipient company, the relay, the question rule and retention, on the permission screen.
            Text(AISetupText.destination(OnlineSettings.kind)).font(.caption.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("caseRead.destination")
            Text("Once you allow this case, your questions in it are sent without a further prompt. You can stop AI for this case at any time in its case file.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            // LS2 — the provider's terms are shown where the permission is asked.
            DisclosureGroup("The AI's terms: retention and use") {
                Text(OnlineSettings.kind.documentTerms).font(.caption2).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.caption)
            // PS2 — the investigator is told the reader is unmeasured on this version.
            Text(AISetupText.accuracy).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 14) {
                Text("\(request.documents.count) documents").font(.caption.weight(.semibold))
                Text(ByteCountFormatter.string(fromByteCount: Int64(request.totalBytes), countStyle: .file)).font(.caption.monospacedDigit())
                Text("about \(request.estimatedTokens.formatted()) tokens").font(.caption.monospacedDigit())
            }
            Text(request.estimate).font(.caption).fixedSize(horizontal: false, vertical: true)
            // AI split AI-44 (owner 2026-11-23) — the agent's steps and token ceiling, and the background case picture.
            if let limits = request.agentLimits {
                Text(limits).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("caseRead.agentLimits")
            }
            // Package B (P1-E) — what the plan has left, beside the estimate.
            if let balance = request.balance {
                Text(balance).font(.caption).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("caseRead.balance")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(request.documents.enumerated()), id: \.offset) { _, item in
                        HStack {
                            Text(item.name).font(.caption).lineLimit(1)
                            Spacer()
                            Text(ByteCountFormatter.string(fromByteCount: Int64(item.bytes), countStyle: .file)).font(.caption2.monospacedDigit())
                        }
                    }
                    // Package B (P0-A display) — what this Mac could not read is named, not silently left out.
                    if !request.notReadable.isEmpty {
                        Divider().padding(.vertical, 4)
                        Text("Not read, or read only in part, on this Mac (\(request.notReadable.count)) — what was not read cannot be sent").font(.caption.weight(.semibold))
                            .accessibilityIdentifier("caseRead.notReadable")
                        ForEach(Array(request.notReadable.enumerated()), id: \.offset) { _, item in
                            Text("\(item.name) — \(item.reason ?? "not read")").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    if !request.excluded.isEmpty {
                        Divider().padding(.vertical, 4)
                        Text("Not sent (\(request.excluded.count))").font(.caption.weight(.semibold))
                        ForEach(Array(request.excluded.enumerated()), id: \.offset) { _, item in
                            Text("\(item.name) — \(item.reason ?? "withheld")").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 200)
            .padding(6)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
            Text("Names and contact details are masked when masking is on; protected source identities never leave this Mac. Everything sent is recorded in Settings › Online.")
                .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            // Owner 2026-12-02 — the investigator's responsibility, beside the button that records the permission.
            Text(AISetupText.responsibility).font(.caption.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("caseConsent.responsibility")
            HStack {
                Button("Not now") { consent.resolve(allow: false) }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Allow for this case") { consent.resolve(allow: true) }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .platformFrame(width: 620)
    }
}

extension CaseReadConsentSheet {
    /// Owner decision 2026-11-30 — what else reading the case sends: the second AI check re-reads the same documents, and
    /// pages the Mac read poorly (every page on Highest Precision) are sent as page images. Release list A3 (2026-12-21): and
    /// every page the Mac read from a picture is sent as a page image so the AI can say whether it is printed or handwritten; A4 (2026-12-22): with the Mac's reading, to say whether it is right.
    static func checksNote(full: Bool) -> String {
        full
            ? String(localized: "On Highest Precision every answer is read a second time in a separate AI reading (and, where the two differ, an AI decides), and every page of these documents that are PDFs or pictures is also sent as a page image so the AI can read it directly and say whether it is printed or handwritten and whether the Mac's reading of it (sent with it) is right. These run in the background; their status is shown under the answer and in the activity list.", bundle: L10n.bundle)
            : String(localized: "Some answers (for example where figures are compared or the first reading found nothing) are read a second time in a separate AI reading; pages the Mac could not read well are sent as page images so the AI can read them directly; and every page the Mac read from a scan or photo is sent as a page image, with the Mac's reading of it, so the AI can say whether it is printed or handwritten and whether that reading is right (only a printed page read well is used without a person's check). These run in the background; their status is shown under the answer and in the activity list.", bundle: L10n.bundle)
    }
}
