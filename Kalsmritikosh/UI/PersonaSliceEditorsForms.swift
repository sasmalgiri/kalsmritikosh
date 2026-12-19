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

// MARK: - B7 Researcher

/// The structured locator (each part when relevant) and the editor's interventions, kept apart from the transcription.
struct ArchivalLocatorEditor: View {
    @Binding var item: ArchivalItem
    @State private var kind: EditorialInterventionKind = .expansion
    @State private var asInSource = ""
    @State private var reading = ""
    @State private var note = ""

    private func part(_ kp: WritableKeyPath<ArchivalLocator, String?>) -> Binding<String> {
        Binding(get: { item.locator?[keyPath: kp] ?? "" },
                set: { var l = item.locator ?? ArchivalLocator(); l[keyPath: kp] = blank($0) ? nil : $0; item.locator = l })
    }

    var body: some View {
        DisclosureGroup(CaseContextText.text("res.loc.title", "Where to find it")) {
            VStack(alignment: .leading, spacing: 4) {
                SliceField(CaseContextText.text("res.loc.collection", "Collection"), text: part(\.collection))
                SliceField(CaseContextText.text("res.loc.series", "Series"), text: part(\.series))
                SliceField(CaseContextText.text("res.loc.box", "Box"), text: part(\.box))
                SliceField(CaseContextText.text("res.loc.folder", "Folder"), text: part(\.folder))
                SliceField(CaseContextText.text("res.loc.item", "Item"), text: part(\.item))
                SliceField(CaseContextText.text("res.loc.creator", "Creator"), text: part(\.creator))
                SliceField(CaseContextText.text("res.loc.date", "Date"), text: part(\.date))
                SliceField(CaseContextText.text("res.loc.digital", "Digital locator"), text: part(\.digitalLocator))
                SliceField(CaseContextText.text("res.loc.access", "Access conditions"), text: part(\.accessConditions))
            }
        }
        DisclosureGroup(CaseContextText.text("res.iv.title", "Editorial interventions (the editor's, not in the source)")) {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(item.interventions ?? []) { v in
                    Text(verbatim: "\(v.kind.label): “\(v.asInSource)” → [\(v.reading)]").font(.caption)   // l10n-exempt: recorded words
                }
                ForEach(item.interventionProblems, id: \.self) { Text($0).font(.caption).foregroundStyle(.orange) }
                HStack {
                    Picker(CaseContextText.text("jrn.ui.kind", "Kind"), selection: $kind) {
                        ForEach(EditorialInterventionKind.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .frame(width: 230)
                    TextField(CaseContextText.text("res.iv.asInSource", "As in the source"), text: $asInSource)
                    TextField(CaseContextText.text("res.iv.reading", "Editor's reading"), text: $reading)
                    TextField(CaseContextText.text("slice.ui.hr.termNote", "Note"), text: $note).frame(width: 120)
                    Button(CaseContextText.text("slice.ui.add", "Add")) {
                        item.interventions = (item.interventions ?? []) + [EditorialIntervention(kind: kind, asInSource: asInSource, reading: reading, note: note)]
                        asInSource = ""; reading = ""; note = ""
                    }
                    .disabled(blank(asInSource))
                }
            }
        }
    }
}

/// The PRISMA 2020 checklist of a systematic review: where each item is reported, or why it does not apply.
struct PRISMAChecklistEditor: View {
    @Binding var review: ResearchReview

    private func entry(_ id: String, _ kp: WritableKeyPath<PRISMAEntry, String?>) -> Binding<String> {
        Binding(get: { review.prismaChecklist?[id]?[keyPath: kp] ?? "" },
                set: { var all = review.prismaChecklist ?? [:]; var e = all[id] ?? PRISMAEntry(); e[keyPath: kp] = blank($0) ? nil : $0; all[id] = e; review.prismaChecklist = all })
    }

    var body: some View {
        DisclosureGroup(String(format: CaseContextText.text("res.prisma.gaps", "%lld applicable item(s) not yet reported"), review.prismaGaps.count)) {
            VStack(alignment: .leading, spacing: 3) {
                Text(PRISMA2020.source).font(.caption2).foregroundStyle(.secondary)
                ForEach(PRISMA2020.items, id: \.id) { item in
                    HStack {
                        Text(verbatim: "\(item.id) \(item.topic)").font(.caption).frame(width: 300, alignment: .leading)   // l10n-exempt: the checklist's own words
                        TextField(review.prismaLocation(item.id) ?? CaseContextText.text("res.prisma.where", "Reported at"), text: entry(item.id, \.location))
                        TextField(CaseContextText.text("res.prisma.na", "Not applicable"), text: entry(item.id, \.notApplicable)).frame(width: 160)
                    }
                }
            }
        }
    }
}

// MARK: - B8 Genealogist

/// The proof elements and what the work still lacks — the same `proofGaps` the status summary and the output read.
struct GenealogyProofEditor: View {
    @Binding var file: GenealogyProofFile
    @State private var statement = ""
    @State private var citation = ""

    private func text(_ kp: WritableKeyPath<GenealogyProofElements, String>) -> Binding<String> {
        Binding(get: { file.proof?[keyPath: kp] ?? "" },
                set: { var p = file.proof ?? GenealogyProofElements(); p[keyPath: kp] = $0; file.proof = p })
    }

    var body: some View {
        SliceBox(title: file.isProofArgument ? CaseContextText.text("slice.gen.proof", "Proof argument")
                                             : CaseContextText.text("gen.stillNeeded", "Not yet a proof argument — still needed")) {
            ForEach(file.proofGaps, id: \.self) { Text($0).font(.caption).foregroundStyle(.orange) }
            SliceField(CaseContextText.text("gen.scope", "Scope and adequacy of the research"), text: text(\.researchScope))
            SliceField(CaseContextText.text("gen.correlation", "Correlation of the evidence"), text: text(\.correlation))
            SliceField(CaseContextText.text("gen.conclusion", "Conclusion"), text: text(\.conclusion))
            ForEach(file.proof?.assertions ?? []) { a in Text(verbatim: "\(a.statement) — \(a.citation)").font(.caption) }   // l10n-exempt: recorded words
            HStack {
                TextField(CaseContextText.text("gen.ui.assertion", "Material assertion"), text: $statement)
                TextField(CaseContextText.text("gen.ui.citation", "Its citation"), text: $citation)
                Button(CaseContextText.text("slice.ui.add", "Add")) {
                    var p = file.proof ?? GenealogyProofElements()
                    p.assertions.append(GenealogyAssertion(statement: statement, citation: citation))
                    file.proof = p; statement = ""; citation = ""
                }
                .disabled(blank(statement))
            }
        }
    }
}

// MARK: - B9 Individual / Family

/// The letter, its enclosures (checked against the case now), the explicit preview of who receives what, the refund and
/// the family binder.
struct PersonalLetterEditor: View {
    @Environment(AppState.self) private var appState
    @Binding var record: PersonalDisputeRecord
    let act: SliceActions
    @State private var requested = ""
    @State private var paid = ""
    @State private var currency = ""

    private func letter(_ kp: WritableKeyPath<ComplaintLetter, String>) -> Binding<String> {
        Binding(get: { record.letter?[keyPath: kp] ?? "" },
                set: { var l = record.letter ?? ComplaintLetter(); l[keyPath: kp] = $0; record.letter = l })
    }
    private func binder(_ kp: WritableKeyPath<FamilyBinder, String>) -> Binding<String> {
        Binding(get: { record.binder?[keyPath: kp] ?? "" },
                set: { var b = record.binder ?? FamilyBinder(); b[keyPath: kp] = $0; record.binder = b })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SliceBox(title: CaseContextText.text("ind.letter.title", "Letter ready to send")) {
                SliceField(CaseContextText.text("ind.l.sender", "Your name"), text: letter(\.senderName))
                SliceField(CaseContextText.text("ind.l.contact", "Your contact details"), text: letter(\.senderContact))
                SliceField(CaseContextText.text("ind.l.recipient", "Recipient"), text: letter(\.recipientName))
                SliceField(CaseContextText.text("ind.l.address", "Recipient's address or email"), text: letter(\.recipientAddress))
                SliceField(CaseContextText.text("ind.l.date", "Date of the letter"), text: letter(\.date))
                SliceField(CaseContextText.text("ind.l.reference", "Order or policy number"), text: letter(\.reference))
                SliceField(CaseContextText.text("ind.l.product", "Product or service"), text: letter(\.product))
                SliceField(CaseContextText.text("ind.l.purchaseDate", "Bought on"), text: letter(\.purchaseDate))
                SliceField(CaseContextText.text("ind.l.amount", "Amount"), text: letter(\.amount))
                SliceField(CaseContextText.text("ind.l.issue", "What went wrong"), text: letter(\.issue))
                SliceField(CaseContextText.text("ind.l.remedy", "What you ask for"), text: letter(\.remedy))
                SliceField(CaseContextText.text("ind.l.replyBy", "Reply expected by"), text: letter(\.replyBy))
                ForEach(record.documents.filter(\.linkedToDispute)) { d in
                    Toggle(d.name, isOn: Binding(get: { record.letter?.enclosures.contains { $0.documentID == d.id } ?? false },
                                                 set: { on in
                                                     if on { do { try record.enclose(d.id) } catch { act.fail(error) } }
                                                     else { record.letter?.enclosures.removeAll { $0.documentID == d.id } }
                                                 }))
                }
                Button(CaseContextText.text("ind.ui.check", "Check the enclosures in the case")) { check() }
                ForEach(record.letterGaps, id: \.self) { Text($0).font(.caption).foregroundStyle(.orange) }
                Text(LocalizedStringKey(record.recipientPreview())).font(.caption).fixedSize(horizontal: false, vertical: true)
            }
            SliceBox(title: CaseContextText.text("ind.ui.refund", "Refund")) {
                HStack {
                    TextField(CaseContextText.text("ind.ui.currency", "Currency"), text: $currency).frame(width: 80)
                    TextField(CaseContextText.text("ind.ui.requested", "Asked for"), text: $requested)
                    TextField(CaseContextText.text("ind.ui.paid", "Paid so far"), text: $paid)
                    Button(CaseContextText.text("slice.ui.add", "Add")) {
                        guard let r = Decimal(string: requested), let p = Decimal(string: paid.isEmpty ? "0" : paid) else { return }
                        record.refund = RefundTracking(currency: currency, requested: r, paid: p)
                    }
                    .disabled(Decimal(string: requested) == nil || currency.isEmpty)
                }
                if let line = record.refundLine { Text(line).font(.caption).foregroundStyle(.orange) }
            }
            SliceBox(title: CaseContextText.text("ind.binder.short", "Family binder")) {
                SliceField(CaseContextText.text("ind.ui.binderFor", "Binder for"), text: binder(\.intendedRecipient))
                SliceField(CaseContextText.text("ind.binder.reviewed", "Last reviewed"), text: binder(\.lastReviewed))
                SliceField(CaseContextText.text("ind.binder.emergency", "Emergency contact"), text: binder(\.emergencyContact))
                ForEach($record.documents) { $d in
                    HStack {
                        Toggle(d.name, isOn: Binding(get: { d.inBinder == true }, set: { d.inBinder = $0 })).frame(width: 220, alignment: .leading)
                        TextField(CaseContextText.text("ind.ui.original", "Where the original is"), text: Binding(get: { d.originalLocation ?? "" },
                                                                                                                  set: { d.originalLocation = blank($0) ? nil : $0 }))
                    }
                }
            }
        }
    }

    private func check() {
        guard let store = appState.personaWorkStore else { return }
        let r = record, actor = act.actor
        Task {
            do { record = try await store.verifyEnclosures(r, actor: actor) } catch { act.fail(error) }
        }
    }
}
