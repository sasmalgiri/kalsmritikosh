//
//  PersonaSliceEditorsForms.swift
//  Kalsmritikosh
//
//  Form standards §B6–B9 (owner instructions 2026-12-12) — the editor controls for what each recipient needs: the
//  journalist's publication, corrections, permissions and attribution; the researcher's archival locator and editorial
//  interventions; the genealogist's proof elements and structured search results; the individual's letter, enclosures,
//  refund and family binder. Every verb calls the record's own rule, so a refusal here is the record's refusal.
//

import SwiftUI

private func blank(_ s: String) -> Bool { s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
private func list(_ s: String) -> [String] {
    s.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
}

// MARK: - B6 Journalist

struct StoryPublicationEditor: View {
    @Binding var story: FactCheckStory
    let act: SliceActions
    @State private var policyName = ""
    @State private var policyVersion = ""
    @State private var policyKinds: Set<StoryCorrectionKind> = [.correction, .clarification]
    @State private var outlet = ""
    @State private var location = ""
    @State private var publishedAt = ""
    @State private var channels = ""
    @State private var reopenReason = ""
    @State private var kind: StoryCorrectionKind = .correction
    @State private var publication: UUID?
    @State private var claim: UUID?
    @State private var original = ""
    @State private var corrected = ""
    @State private var grounds = ""
    @State private var approvedBy = ""
    @State private var correctedAt = ""
    @State private var corrChannels = ""
    @State private var fileName = ""
    @State private var caption = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            permissionsBox
            SliceBox(title: CaseContextText.text("jrn.ui.publication", "Publication and corrections")) {
                ForEach(story.publicationHistory) { p in
                    Text(verbatim: "\(p.revision) · \(p.outlet) · \(p.location) · \(p.publishedAt)").font(.caption)   // l10n-exempt: recorded values
                }
                policyRow
                Divider()
                SliceField(CaseContextText.text("jrn.ui.outlet", "Outlet"), text: $outlet)
                SliceField(CaseContextText.text("jrn.ui.location", "URL or edition"), text: $location)
                SliceField(CaseContextText.text("jrn.ui.publishedAt", "Published at"), text: $publishedAt)
                SliceField(CaseContextText.text("jrn.ui.channels", "Channels (comma-separated)"), text: $channels)
                Button(CaseContextText.text("jrn.ui.recordPublication", "Record this publication")) {
                    do { try story.recordPublication(outlet: outlet, location: location, publishedAt: publishedAt, channels: list(channels), by: act.actor); act.save() }
                    catch { act.fail(error) }
                }
                Divider()
                HStack {
                    TextField(CaseContextText.text("jrn.ui.reopenWhy", "Why it is reopened"), text: $reopenReason)
                    Button(CaseContextText.text("jrn.ui.reopen", "Reopen")) {
                        do { try story.reopen(reason: reopenReason, by: act.actor); reopenReason = ""; act.save() } catch { act.fail(error) }
                    }
                }
                correctionRow
            }
            attachmentsBox
        }
    }

    private var policyRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let p = story.outletPolicy {
                Text(verbatim: "\(p.name) · \(p.version) · " + p.kinds.map(\.label).joined(separator: ", ")).font(.caption)   // l10n-exempt: recorded values
            }
            HStack {
                TextField(CaseContextText.text("jrn.ui.policy", "Outlet's corrections policy"), text: $policyName)
                TextField(CaseContextText.text("jrn.ui.version", "Version"), text: $policyVersion).frame(width: 110)
            }
            HStack {
                ForEach(StoryCorrectionKind.allCases, id: \.self) { k in
                    Toggle(k.label, isOn: Binding(get: { policyKinds.contains(k) }, set: { if $0 { policyKinds.insert(k) } else { policyKinds.remove(k) } }))
                }
                Button(CaseContextText.text("jrn.ui.setPolicy", "Use this policy")) {
                    story.outletPolicy = StoryOutletPolicy(name: policyName, version: policyVersion, kinds: StoryCorrectionKind.allCases.filter { policyKinds.contains($0) })
                }
                .disabled(blank(policyName) || blank(policyVersion) || policyKinds.isEmpty)
            }
        }
    }

    private var correctionRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Picker(CaseContextText.text("jrn.ui.kind", "Kind"), selection: $kind) {
                    ForEach(StoryCorrectionKind.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Picker(CaseContextText.text("jrn.ui.revision", "Revision"), selection: $publication) {
                    Text(verbatim: "—").tag(UUID?.none)
                    ForEach(story.publicationHistory) { p in Text(verbatim: "\(p.revision) · \(p.publishedAt)").tag(UUID?.some(p.id)) }   // l10n-exempt: recorded values
                }
                Picker(CaseContextText.text("jrn.ui.claim", "Claim"), selection: $claim) {
                    Text(verbatim: "—").tag(UUID?.none)
                    ForEach(story.claims) { c in Text(verbatim: c.wording).tag(UUID?.some(c.id)) }   // l10n-exempt: the claim's words
                }
            }
            SliceField(CaseContextText.text("jrn.notice.original", "It said"), text: $original)
            SliceField(CaseContextText.text("jrn.notice.corrected", "It now says"), text: $corrected)
            SliceField(CaseContextText.text("jrn.notice.grounds", "Grounds"), text: $grounds)
            SliceField(CaseContextText.text("jrn.notice.approved", "Approved by the editor"), text: $approvedBy)
            SliceField(CaseContextText.text("jrn.ui.correctedAt", "Corrected at"), text: $correctedAt)
            SliceField(CaseContextText.text("jrn.ui.channels", "Channels (comma-separated)"), text: $corrChannels)
            Button(CaseContextText.text("jrn.ui.recordCorrection", "Record the notice")) {
                guard let publication else { act.fail(PersonaWorkError.notFound); return }
                do {
                    try story.addCorrection(kind, publication: publication, claim: claim, original: original, corrected: corrected, grounds: grounds,
                                            approvedBy: approvedBy, correctedAt: correctedAt, channels: list(corrChannels), by: act.actor)
                    original = ""; corrected = ""; grounds = ""
                    act.save()
                } catch { act.fail(error) }
            }
        }
    }

    private func grant(_ on: Bool) -> StoryGrant? { on ? StoryGrant(grantedBy: act.actor, basis: CaseContextText.text("jrn.ui.editorGrant", "Editor's clearance")) : nil }

    private var permissionsBox: some View {
        SliceBox(title: CaseContextText.text("jrn.ui.permissions", "Permissions and attribution")) {
            Picker(CaseContextText.text("jrn.ui.placement", "Attribution placement"), selection: Binding(
                get: { story.attributionStyle?.placement ?? .afterParagraph },
                set: { var s = story.attributionStyle ?? StoryAttributionStyle(); s.placement = $0; story.attributionStyle = s })) {
                ForEach(StoryAttributionPlacement.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .frame(maxWidth: 420)
            ForEach(Array(story.paragraphs.enumerated()), id: \.element.id) { n, p in
                Toggle(String(format: CaseContextText.text("jrn.ui.cleared", "Paragraph %lld cleared for publication"), n + 1), isOn: Binding(
                    get: { story.permissions?.publishable[p.id] != nil },
                    set: { var x = story.permissions ?? StoryPermissions(); x.publishable[p.id] = grant($0); story.permissions = x }))
            }
            ForEach(story.sources.filter { $0.permission != .onRecord }) { s in
                VStack(alignment: .leading, spacing: 3) {
                    Toggle(String(format: CaseContextText.text("jrn.ui.attrCleared", "Attribution “%@” cleared"), s.publicAttribution), isOn: Binding(
                        get: { story.permissions?.attribution[s.id] != nil },
                        set: { var x = story.permissions ?? StoryPermissions(); x.attribution[s.id] = grant($0); story.permissions = x }))
                    TextField(CaseContextText.text("jrn.ui.phrasing", "Attribution as printed (the editor's words)"), text: Binding(
                        get: { story.attributionStyle?.phrasing[s.id] ?? "" },
                        set: { var st = story.attributionStyle ?? StoryAttributionStyle(); st.phrasing[s.id] = blank($0) ? nil : $0; story.attributionStyle = st }))
                    TextField(CaseContextText.text("jrn.ui.knownTo", "Who may know the identity (comma-separated)"), text: Binding(
                        get: { (story.permissions?.identityKnownTo[s.id] ?? []).joined(separator: ", ") },
                        set: { var x = story.permissions ?? StoryPermissions(); x.identityKnownTo[s.id] = list($0); story.permissions = x }))
                }
            }
        }
    }

    private var attachmentsBox: some View {
        SliceBox(title: CaseContextText.text("jrn.attachments", "Attachments")) {
            ForEach(story.attachments ?? []) { a in Text(verbatim: "\(a.filename) — \(a.caption)").font(.caption) }   // l10n-exempt: recorded values
            HStack {
                TextField(CaseContextText.text("jrn.ui.fileName", "File name"), text: $fileName)
                TextField(CaseContextText.text("jrn.ui.caption", "Caption"), text: $caption)
                Button(CaseContextText.text("slice.ui.add", "Add")) {
                    story.attachments = (story.attachments ?? []) + [StoryAttachment(filename: fileName, caption: caption)]
                    fileName = ""; caption = ""
                }
                .disabled(blank(fileName))
            }
        }
    }
}
