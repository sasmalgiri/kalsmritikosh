//
//  AnswerCheckLine.swift
//  Kalsmritikosh
//
//  Owner decision 2026-11-30 — the second AI check's status under an answer, live: what it is doing while it runs in the
//  background (the person keeps working), then what it found. A decided answer is shown beside the first, labelled, and
//  can be opened; it never replaces the first answer.
//

import SwiftUI

struct AnswerCheckLine: View {
    let status: AnswerCheck.Status
    @State private var showDecided = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if status.isFinished {
                    Image(systemName: icon).foregroundStyle(tint)
                } else {
                    ProgressView().controlSize(.small)
                }
                Text(status.line)
                    .font(.caption)
                    .foregroundStyle(status.isFinished ? tint : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !status.isFinished {
                let p = status.progress
                ProgressView(value: Double(p.done), total: Double(p.total))
                    .progressViewStyle(.linear)
                    .frame(maxWidth: 220)
                    .accessibilityLabel("Second AI check, step \(p.done + 1) of \(p.total)")
            }
            if case .finished(_, _, let decided?) = status.step {
                DisclosureGroup(isExpanded: $showDecided) {
                    Text(decided)
                        .font(.callout)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                } label: {
                    Text("Show the decided answer (AI decision, every quote checked)").font(.caption.weight(.semibold))
                }
                .accessibilityIdentifier("ask.answerCheck.decided")
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ask.answerCheck")
        // Deep-dive fix (2026-12-02): a check that finishes minutes later is announced, not changed silently.
        .onChange(of: status.isFinished) { _, finished in
            if finished { AccessibilityNotification.Announcement(status.line).post() }
        }
    }

    private var icon: String {
        guard case .finished(let o, _, _) = status.step else { return "hourglass" }
        switch o {
        case .agrees: return "checkmark.seal"
        case .decided: return "scale.3d"
        case .differs: return "exclamationmark.triangle"
        case .failed: return "xmark.circle"
        }
    }

    private var tint: Color {
        guard case .finished(let o, _, _) = status.step else { return .secondary }
        switch o {
        case .agrees: return .green
        case .decided: return .blue
        case .differs: return .orange
        case .failed: return .secondary
        }
    }
}
