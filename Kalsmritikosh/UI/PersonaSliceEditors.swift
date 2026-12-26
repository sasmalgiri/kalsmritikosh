//
//  PersonaSliceEditors.swift
//  Kalsmritikosh
//
//  CS5b — each persona slice's own fields and verbs, following its working environment in the Professional Workspace
//  Specification. Every verb calls the slice's own rule (classifyAndAdvance, decide, add, resolve, addSearch, close,
//  setStatus, acknowledged …), so a refused step is refused here exactly as in the record, with the record's words.
//  The screen around them (PersonaSliceHost) saves, records decisions and issues.
//

import SwiftUI
import os

/// A titled group of a slice screen.
struct SliceBox<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content
    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) { content() }.frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text(title).font(.headline)
        }
    }
}

/// A field whose label stays visible once it is filled (a placeholder alone disappears).
struct SliceField: View {
    let label: String
    @Binding var text: String
    init(_ label: String, text: Binding<String>) { self.label = label; _text = text }
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label).font(.callout).foregroundStyle(.secondary).frame(width: 190, alignment: .leading)
            TextField(label, text: $text).textFieldStyle(.roundedBorder)
        }
    }
}

private func blank(_ s: String) -> Bool { s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
private func clean(_ s: String) -> String? { blank(s) ? nil : s.trimmingCharacters(in: .whitespacesAndNewlines) }

// MARK: - 2 Lawyer — preview beside coding, privilege, reason, further review; save and advance

struct LawyerSliceEditor: View {
    @Binding var review: PrivilegeReview
    let act: SliceActions
    @State private var classification = ""
    @State private var reason = ""
    @State private var furtherReview = false
    @State private var newName = ""
    @State private var newPreview = ""
    @State private var newRecipients = ""
    @State private var newRestricted = ""
    @State private var newAttachments = ""
    @State private var agreedLabel = ""
    @State private var agreedWith = ""
    @State private var agreedOn = ""
    @State private var executionEvidence = ""

    private var current: Int? { review.items.indices.contains(review.cursor) ? review.cursor : nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(review.scheme.label, systemImage: "building.columns").font(.caption).foregroundStyle(.secondary)
            let classifiedCount = review.items.count - review.remaining
            let totalCount = review.items.count
            Text(String(localized: "Documents classified: \(classifiedCount) of \(totalCount)", bundle: L10n.bundle,
                        comment: "Privilege review progress. Arguments: documents classified so far, documents in the review."))
                .font(.caption.weight(.semibold))
            HStack(alignment: .top, spacing: 14) {
                queue.frame(width: 230)
                if let i = current { reviewPane(i) } else { doneNote }
            }
            addDocument
            logSettings
            if review.scheme == .indiaPilot { certificateSection }
        }
    }

    private var queue: some View {
        SliceBox(title: CaseContextText.text("slice.ui.law.queue", "Review queue")) {
            if review.items.isEmpty { Text(CaseContextText.text("slice.ui.law.emptyQueue", "Add the documents to review below.")).font(.caption).foregroundStyle(.secondary) }
            ForEach(Array(review.items.enumerated()), id: \.element.id) { n, item in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: n == review.cursor ? "arrowtriangle.right.fill" : item.classification == nil ? "circle" : "checkmark.circle.fill")
                        .foregroundStyle(item.classification == nil ? Color.secondary : Color.green).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.documentName).font(.callout).lineLimit(2)
                        Text(label(item.classification) + (item.furtherReview ? " · " + CaseContextText.text("slice.law.further", "flagged for further review") : ""))
                            .font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func label(_ code: String?) -> String {
        review.classifications.first { $0.id == code }?.label ?? CaseContextText.text("slice.law.unclassified", "Not yet classified")
    }

    private func reviewPane(_ i: Int) -> some View {
        let item = review.items[i]
        return HStack(alignment: .top, spacing: 12) {
            SliceBox(title: item.documentName) {
                Text(item.preview.isEmpty ? CaseContextText.text("slice.ui.law.noPreview", "No excerpt was given for this document.") : item.preview)
                    .font(.callout).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                if !item.recipients.isEmpty {
                    Text(CaseContextText.text("slice.law.recipients", "Recipients")).font(.caption.weight(.semibold))
                    ForEach(Array(item.recipients.enumerated()), id: \.offset) { r, rec in
                        Toggle(String(format: CaseContextText.text("slice.ui.law.withhold", "Withhold “%@” from the outgoing copy"), rec.name),
                               isOn: Binding(get: { review.items[i].recipients[r].restricted }, set: { review.items[i].recipients[r].restricted = $0 }))
                            .font(.caption)
                    }
                }
                if !item.recipients.isEmpty || !item.attachments.isEmpty {
                    Button(CaseContextText.text("slice.ui.law.checkCopy", "Check the outgoing redacted copy")) { checkCopy(item) }
                        .controlSize(.small)
                    if let c = review.redactedCopies.first(where: { $0.itemID == item.id }) {
                        Label(c.validated ? CaseContextText.text("slice.law.copyValid", "Outgoing redacted copy validated")
                                          : CaseContextText.text("slice.law.copyInvalid", "Outgoing redacted copy FAILED validation"),
                              systemImage: c.validated ? "checkmark.shield" : "xmark.shield")
                            .font(.caption).foregroundStyle(c.validated ? .green : .red)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            SliceBox(title: CaseContextText.text("slice.ui.law.coding", "Classification")) {
                Picker(CaseContextText.text("slice.ui.law.classification", "Classification"), selection: $classification) {
                    Text(CaseContextText.text("slice.ui.choose", "Choose…")).tag("")
                    ForEach(review.classifications, id: \.id) { Text($0.label).tag($0.id) }
                }
                .labelsHidden()
                TextField(CaseContextText.text("slice.ui.law.reason", "Reason (required when withheld)"), text: $reason, axis: .vertical)
                    .lineLimit(2...4)
                Toggle(CaseContextText.text("slice.ui.law.further", "Flag for further review"), isOn: $furtherReview)
                ForEach(Array(item.attachments.enumerated()), id: \.element.id) { a, att in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(format: CaseContextText.text("slice.ui.law.attachment", "Attachment: %@"), att.name)).font(.caption.weight(.semibold))
                        Picker(att.name, selection: Binding(get: { review.items[i].attachments[a].classification }, set: { review.items[i].attachments[a].classification = $0 })) {
                            ForEach(review.classifications, id: \.id) { Text($0.label).tag($0.id) }
                        }
                        .labelsHidden()
                        TextField(CaseContextText.text("slice.ui.law.attReason", "Why it is withheld"),
                                  text: Binding(get: { review.items[i].attachments[a].reason }, set: { review.items[i].attachments[a].reason = $0 }))
                    }
                }
                logDetails(i)
                Button(CaseContextText.text("slice.ui.law.saveNext", "Save and next")) { saveAndAdvance() }
                    .buttonStyle(.borderedProminent)
                    .disabled(reason: classification.isEmpty ? CaseContextText.text("slice.ui.law.chooseFirst", "Choose a classification first.") : nil)
                    .accessibilityIdentifier("slice.law.saveNext")
            }
            .frame(width: 300)
        }
    }

    private var doneNote: some View {
        SliceBox(title: CaseContextText.text("slice.ui.law.coding", "Classification")) {
            Text(review.items.isEmpty ? CaseContextText.text("slice.ui.law.emptyQueue", "Add the documents to review below.")
                                      : CaseContextText.text("slice.law.done", "Every document is classified."))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var addDocument: some View {
        DisclosureGroup(CaseContextText.text("slice.ui.law.add", "Add a document to the review")) {
            VStack(alignment: .leading, spacing: 6) {
                TextField(CaseContextText.text("slice.ui.law.docName", "Document (name or control number)"), text: $newName)
                TextField(CaseContextText.text("slice.ui.law.preview", "Excerpt as received"), text: $newPreview, axis: .vertical).lineLimit(2...5)
                TextField(CaseContextText.text("slice.ui.law.recipientsField", "Recipients (separated by ;)"), text: $newRecipients)
                TextField(CaseContextText.text("slice.ui.law.restrictedField", "Of those, withheld from the outgoing copy (separated by ;)"), text: $newRestricted)
                TextField(CaseContextText.text("slice.ui.law.attachmentsField", "Attachments (separated by ;)"), text: $newAttachments)
                Button(CaseContextText.text("slice.ui.add", "Add")) { addItem() }
                    .disabled(reason: blank(newName) ? CaseContextText.text("slice.ui.law.nameFirst", "Name the document.") : nil)
            }
            .padding(.top, 4)
        }
    }

    // MARK: Form standards §B2 — the log's metadata, columns, agreed categories and the India certificate worksheet

    private func text(_ i: Int, _ kp: WritableKeyPath<PrivilegeReviewItem, String?>) -> Binding<String> {
        Binding(get: { review.items[i][keyPath: kp] ?? "" }, set: { review.items[i][keyPath: kp] = $0.isEmpty ? nil : $0 })
    }

    private func peopleBinding(_ i: Int) -> Binding<String> {
        Binding(get: { (review.items[i].cc ?? []).map(\.name).joined(separator: "; ") },
                set: { v in review.items[i].cc = names(v).map { PrivilegeRecipient(name: $0, restricted: false) } })
    }

    private func relatedBinding(_ i: Int) -> Binding<String> {
        Binding(get: { (review.items[i].relatedDocuments ?? []).joined(separator: "; ") }, set: { review.items[i].relatedDocuments = names($0) })
    }

    @ViewBuilder
    private func logDetails(_ i: Int) -> some View {
        DisclosureGroup(CaseContextText.text("slice.ui.law.details", "Log details")) {
            VStack(alignment: .leading, spacing: 4) {
                TextField(PrivilegeLogColumn.control.label, text: text(i, \.controlNumber))
                TextField(PrivilegeLogColumn.date.label, text: text(i, \.documentDate))
                TextField(PrivilegeLogColumn.type.label, text: text(i, \.documentType))
                TextField(CaseContextText.text("slice.ui.law.author", "Author"), text: text(i, \.author))
                TextField(CaseContextText.text("slice.ui.law.role", "Author's role"), text: text(i, \.authorRole))
                TextField(CaseContextText.text("slice.ui.law.cc", "CC (separated by ;)"), text: peopleBinding(i))
                ForEach(Array((review.items[i].cc ?? []).enumerated()), id: \.offset) { n, rec in
                    Toggle(String(format: CaseContextText.text("slice.ui.law.withhold", "Withhold “%@” from the outgoing copy"), rec.name),
                           isOn: Binding(get: { review.items[i].cc?[n].restricted ?? false }, set: { review.items[i].cc?[n].restricted = $0 }))
                        .font(.caption)
                }
                TextField(CaseContextText.text("slice.ui.law.neutral", "Neutral description (what it is, never what it says)"), text: text(i, \.neutralDescription), axis: .vertical)
                    .lineLimit(1...3)
                Picker(PrivilegeLogColumn.disposition.label, selection: Binding(get: { review.items[i].disposition }, set: { review.items[i].disposition = $0 })) {
                    Text(CaseContextText.text("slice.ui.choose", "Choose…")).tag(PrivilegeDisposition?.none)
                    ForEach(PrivilegeDisposition.allCases, id: \.self) { Text($0.label).tag(PrivilegeDisposition?.some($0)) }
                }
                TextField(CaseContextText.text("slice.ui.law.related", "Related documents (separated by ;)"), text: relatedBinding(i))
                ForEach(review.descriptionLeaks, id: \.self) { Text($0).font(.caption).foregroundStyle(.red) }
            }
            .font(.caption)
        }
    }

    private func columnOn(_ c: PrivilegeLogColumn) -> Binding<Bool> {
        Binding(get: { review.printedColumns.contains(c) }, set: { on in
            let current = Set(review.printedColumns)
            let next = on ? current.union([c]) : current.subtracting([c])
            review.columns = PrivilegeLogColumn.allCases.filter { next.contains($0) }
        })
    }

    private var logSettings: some View {
        DisclosureGroup(CaseContextText.text("slice.ui.law.settings", "Log columns and agreed categories")) {
            VStack(alignment: .leading, spacing: 6) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), alignment: .leading)], alignment: .leading) {
                    ForEach(PrivilegeLogColumn.allCases, id: \.self) { c in Toggle(c.label, isOn: columnOn(c)).font(.caption) }
                }
                ForEach(review.agreedCategories ?? []) { c in
                    Text(c.label + " — " + String(format: CaseContextText.text("slice.law.agreed.with", "agreed with %1$@ on %2$@"), c.agreedWith, c.agreedOn)).font(.caption)
                }
                HStack {
                    TextField(CaseContextText.text("slice.ui.law.agreedLabel", "Agreed category"), text: $agreedLabel)
                    TextField(CaseContextText.text("slice.ui.law.agreedWith", "Agreed with"), text: $agreedWith)
                    TextField(CaseContextText.text("slice.ui.law.agreedOn", "Agreed on"), text: $agreedOn)
                    Button(CaseContextText.text("slice.ui.add", "Add")) {
                        do { _ = try review.agreeCategory(label: agreedLabel, agreedWith: agreedWith, agreedOn: agreedOn); agreedLabel = ""; agreedWith = ""; agreedOn = "" }
                        catch { act.fail(error) }
                    }
                }
            }
            .padding(.top, 4)
        }
    }

    private func certField(_ n: Int, _ kp: WritableKeyPath<BSAElectronicRecordCertificate, String>) -> Binding<String> {
        Binding(get: { review.certificates?[n][keyPath: kp] ?? "" }, set: { review.certificates?[n][keyPath: kp] = $0 })
    }

    @ViewBuilder
    private func partFields(_ n: Int, _ part: WritableKeyPath<BSAElectronicRecordCertificate, BSACertificatePart>, _ title: String) -> some View {
        Text(title).font(.caption.weight(.semibold))
        TextField(CaseContextText.text("bsa.l.suppliedBy", "Supplied by"), text: certField(n, part.appending(path: \.suppliedBy)))
        TextField(CaseContextText.text("bsa.l.device", "Device or source"), text: certField(n, part.appending(path: \.deviceOrSource)))
        TextField(CaseContextText.text("bsa.l.declarations", "Declarations (as printed in the official form)"), text: certField(n, part.appending(path: \.declarationsAsPrinted)), axis: .vertical)
            .lineLimit(1...4)
        HStack {
            TextField(CaseContextText.text("bsa.field.algorithm", "hash algorithm"), text: certField(n, part.appending(path: \.hashAlgorithm)))
            TextField(CaseContextText.text("bsa.field.hash", "hash value"), text: certField(n, part.appending(path: \.hashValue)))
        }
        HStack {
            TextField(CaseContextText.text("bsa.l.signedBy", "To be signed by"), text: certField(n, part.appending(path: \.signedBy)))
            TextField(CaseContextText.text("bsa.field.signedOn", "date signed"), text: certField(n, part.appending(path: \.signedOn)))
            TextField(CaseContextText.text("bsa.field.signedAt", "place signed"), text: certField(n, part.appending(path: \.signedAt)))
        }
        TextField(CaseContextText.text("bsa.field.signature", "evidence of the signature"), text: certField(n, part.appending(path: \.signatureEvidence)))
    }

    private var certificateSection: some View {
        DisclosureGroup(CaseContextText.text("bsa.title", "Electronic record certificate — worksheet")) {
            VStack(alignment: .leading, spacing: 6) {
                Text(CaseContextText.text("bsa.ui.note", "Structure only: copy the declarations from the current official form. It stays a draft until both parts are signed and the execution is recorded with its evidence.")).font(.caption).foregroundStyle(.secondary)
                ForEach(Array((review.certificates ?? []).enumerated()), id: \.element.id) { n, c in
                    VStack(alignment: .leading, spacing: 4) {
                        TextField(CaseContextText.text("bsa.record", "Electronic record"), text: certField(n, \.record))
                        partFields(n, \.partA, CaseContextText.text("bsa.partA", "Part A"))
                        partFields(n, \.partB, CaseContextText.text("bsa.partB", "Part B"))
                        Toggle(CaseContextText.text("bsa.enclosed", "enclosed"), isOn: Binding(get: { review.certificates?[n].hashReportEnclosed ?? false },
                                                                                              set: { review.certificates?[n].hashReportEnclosed = $0 }))
                        TextField(CaseContextText.text("bsa.field.report", "the enclosed hash report"), text: certField(n, \.hashReportReference))
                        Text(c.status == .executed ? CaseContextText.text("bsa.executed", "EXECUTED — evidence recorded") : CaseContextText.text("bsa.draft", "DRAFT — not executed"))
                            .font(.caption.weight(.semibold))
                        if c.status == .draft {
                            HStack {
                                TextField(CaseContextText.text("bsa.evidence", "Evidence of execution"), text: $executionEvidence)
                                Button(CaseContextText.text("bsa.ui.record", "Record as executed")) { recordExecuted(n) }
                            }
                        }
                    }
                    .font(.caption)
                }
                Button(CaseContextText.text("bsa.ui.add", "Add a certificate worksheet")) {
                    review.certificates = (review.certificates ?? []) + [BSAElectronicRecordCertificate(record: "")]
                }
            }
            .padding(.top, 4)
        }
    }

    private func recordExecuted(_ n: Int) {
        guard var c = review.certificates?[n] else { return }
        do { try c.recordExecuted(evidence: executionEvidence, by: act.actor); review.certificates?[n] = c; executionEvidence = ""; act.save() }
        catch { act.fail(error) }
    }

    private func names(_ s: String) -> [String] { s.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }

    private func addItem() {
        let restricted = Set(names(newRestricted).map { $0.lowercased() })
        let recipients = names(newRecipients).map { PrivilegeRecipient(name: $0, restricted: restricted.contains($0.lowercased())) }
        let attachments = names(newAttachments).map { PrivilegeAttachment(name: $0, classification: "none", reason: "") }
        review.items.append(PrivilegeReviewItem(documentName: newName.trimmingCharacters(in: .whitespaces), preview: newPreview, recipients: recipients, attachments: attachments))
        newName = ""; newPreview = ""; newRecipients = ""; newRestricted = ""; newAttachments = ""
    }

    private func saveAndAdvance() {
        do {
            try review.classifyAndAdvance(classification: classification, reason: reason, furtherReview: furtherReview, by: act.actor)
            classification = ""; reason = ""; furtherReview = false
            act.save()
        } catch { act.fail(error) }
    }

    private func checkCopy(_ item: PrivilegeReviewItem) {
        let original = "To: " + item.recipients.map(\.name).joined(separator: "; ") + "\nAttached: " + item.attachments.map(\.name).joined(separator: ", ") + "\n" + item.preview   // l10n-exempt: the document text the redacted copy is made from
        do { _ = try review.redactedCopy(of: item.id, original: original) } catch { act.fail(error) }
    }
}

// MARK: - 3 HR / Compliance — allegations, their outcomes; recipient, hearing decision-maker, appeal reviewer as events

extension WIConcept {
    var label: String {
        switch self {
        case .allegation: return CaseContextText.text("slice.ui.hr.concept.allegation", "Allegation")
        case .respondent: return CaseContextText.text("slice.ui.hr.concept.respondent", "Respondent")
        case .complainant: return CaseContextText.text("slice.ui.hr.concept.complainant", "Complainant")
        case .hearing: return CaseContextText.text("slice.ui.hr.concept.hearing", "Hearing")
        case .decisionMaker: return CaseContextText.text("slice.ui.hr.concept.decisionMaker", "Decision-maker")
        case .appeal: return CaseContextText.text("slice.ui.hr.concept.appeal", "Appeal")
        case .writtenWarning: return CaseContextText.text("slice.ui.hr.concept.writtenWarning", "Written warning")
        case .finding: return CaseContextText.text("slice.ui.hr.concept.finding", "Finding")
        }
    }
}

struct WorkplaceSliceEditor: View {
    @Binding var record: WorkplaceProcessRecord
    let act: SliceActions
    @State private var newAllegation = ""
    @State private var outcome: [UUID: WIAllegationOutcome] = [:]
    @State private var reasoning: [UUID: String] = [:]
    @State private var eventKind: WIProcessEvent.Kind = .reportDelivered
    @State private var person = ""
    @State private var recordedBy = ""
    @State private var authority = ""
    @State private var summary = ""
    @State private var term = ""
    @State private var concept: WIConcept = .writtenWarning
    @State private var meaningsMatch = false
    @State private var termNote = ""
    @State private var independence = ""
    @State private var witnessName = ""
    @State private var witnessSummary = ""
    @State private var witnessFor: Set<UUID> = []
    @State private var newRecommendation = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker(CaseContextText.text("slice.ui.hr.standard", "Standard of proof"), selection: $record.standard) {
                ForEach(WIStandard.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .frame(maxWidth: 420)
            reportFields
            allegations
            witnessesBox
            events
            terms
        }
        .onAppear { if recordedBy.isEmpty { recordedBy = act.actor } }
    }

    private var allegations: some View {
        SliceBox(title: CaseContextText.text("slice.hr.allegations", "Allegations")) {
            ForEach(Array(record.allegations.enumerated()), id: \.element.id) { i, a in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(verbatim: "\(i + 1). \(a.allegation)").font(.callout.weight(.medium))   // l10n-exempt: a number and the person's own words
                        Spacer()
                        Text(a.outcome?.label ?? CaseContextText.text("slice.hr.undecided", "Not yet decided"))
                            .font(.caption.bold()).foregroundStyle(a.outcome == nil ? Color.orange : Color.green)
                    }
                    Picker(CaseContextText.text("slice.ui.hr.response", "Put to the respondent"),
                           selection: Binding(get: { record.allegations[i].response }, set: { record.allegations[i].response = $0 })) {
                        ForEach(WIResponseState.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .frame(maxWidth: 460)
                    if !a.reasoning.isEmpty { Text(a.reasoning).font(.caption).foregroundStyle(.secondary) }
                    allegationDetails(i)
                    if a.response == .notYetPut {
                        Text(CaseContextText.text("slice.hr.response", "Put the allegation to the respondent before deciding it."))
                            .font(.caption).foregroundStyle(.orange)
                    } else {
                    HStack {
                        Picker(CaseContextText.text("slice.ui.hr.outcome", "Outcome"), selection: Binding(get: { outcome[a.id] ?? a.outcome ?? .substantiated }, set: { outcome[a.id] = $0 })) {
                            ForEach(WIAllegationOutcome.allCases, id: \.self) { Text($0.label).tag($0) }
                        }
                        .frame(maxWidth: 260)
                        TextField(CaseContextText.text("slice.ui.hr.reasoning", "Reasons for this allegation's outcome"),
                                  text: Binding(get: { reasoning[a.id] ?? "" }, set: { reasoning[a.id] = $0 }))
                        Button(CaseContextText.text("slice.ui.hr.decide", "Decide")) {
                            do {
                                try record.decide(allegation: a.id, outcome: outcome[a.id] ?? a.outcome ?? .substantiated, reasoning: reasoning[a.id] ?? "")
                                reasoning[a.id] = nil
                            } catch { act.fail(error) }
                        }
                    }
                    }
                }
                .padding(.vertical, 2)
                Divider()
            }
            HStack {
                TextField(CaseContextText.text("slice.ui.hr.newAllegation", "New allegation, in the complaint's words"), text: $newAllegation)
                Button(CaseContextText.text("slice.ui.add", "Add")) {
                    record.allegations.append(WIAllegationResult(allegation: newAllegation.trimmingCharacters(in: .whitespaces)))
                    newAllegation = ""
                }
                .disabled(reason: blank(newAllegation) ? CaseContextText.text("slice.ui.hr.allegationFirst", "Write the allegation.") : nil)
            }
        }
    }

    private func kindLabel(_ k: WIProcessEvent.Kind) -> String { record.eventLabel(k) }

    // MARK: Form standards §B3 — the complete report's fields, witnesses, recommendations and the decision-maker rule

    private func opt(_ kp: WritableKeyPath<WorkplaceProcessRecord, String?>) -> Binding<String> {
        Binding(get: { record[keyPath: kp] ?? "" }, set: { record[keyPath: kp] = $0.isEmpty ? nil : $0 })
    }

    private func lines(_ i: Int, _ kp: WritableKeyPath<WIAllegationResult, [String]?>) -> Binding<String> {
        Binding(get: { (record.allegations[i][keyPath: kp] ?? []).joined(separator: "\n") },
                set: { record.allegations[i][keyPath: kp] = $0.split(separator: "\n").map(String.init) })
    }

    private func field(_ i: Int, _ kp: WritableKeyPath<WIAllegationResult, String?>) -> Binding<String> {
        Binding(get: { record.allegations[i][keyPath: kp] ?? "" }, set: { record.allegations[i][keyPath: kp] = $0.isEmpty ? nil : $0 })
    }

    private func ruleBinding(_ exception: Bool) -> Binding<String> {
        Binding(get: { exception ? (record.decisionMakerRule?.permittedException ?? "") : (record.decisionMakerRule?.procedure ?? "") }, set: { v in
            var r = record.decisionMakerRule ?? WIDecisionMakerRule(procedure: "")
            if exception { r.permittedException = v.isEmpty ? nil : v } else { r.procedure = v }
            record.decisionMakerRule = (r.procedure.isEmpty && r.permittedException == nil) ? nil : r
        })
    }

    private var reportFields: some View {
        DisclosureGroup(CaseContextText.text("slice.hr.report", "Investigation report")) {
            VStack(alignment: .leading, spacing: 4) {
                if record.isReportFrozen {
                    Label(CaseContextText.text("slice.ui.hr.frozen", "Frozen: an appeal arrived. The report is issued as it stood then."), systemImage: "lock")
                        .font(.caption).foregroundStyle(.orange)
                }
                TextField(CaseContextText.text("slice.hr.mandate", "Mandate"), text: opt(\.mandate), axis: .vertical).lineLimit(1...3)
                TextField(CaseContextText.text("slice.hr.method", "Method"), text: opt(\.method), axis: .vertical).lineLimit(1...3)
                TextField(CaseContextText.text("slice.hr.rule", "Decision-maker rule"), text: ruleBinding(false))
                TextField(CaseContextText.text("slice.hr.exception", "permitted exception"), text: ruleBinding(true))
                TextField(CaseContextText.text("slice.ui.hr.summaryFor", "Outcome summary for (a person an allegation concerns)"), text: opt(\.summaryRecipient))
                ForEach(record.recommendations ?? [], id: \.self) { Text("• " + $0).font(.caption) }   // l10n-exempt: a bullet and the person's own words
                HStack {
                    TextField(CaseContextText.text("slice.hr.recommendations", "Recommendations"), text: $newRecommendation)
                    Button(CaseContextText.text("slice.ui.add", "Add")) {
                        record.recommendations = (record.recommendations ?? []) + [newRecommendation]; newRecommendation = ""
                    }
                    .disabled(reason: blank(newRecommendation) ? CaseContextText.text("slice.ui.hr.recFirst", "Write the recommendation.") : nil)
                }
                TextField(CaseContextText.text("slice.ui.hr.recBy", "Recommendations authorised by (empty: none are printed)"), text: opt(\.recommendationsAuthorisedBy))
            }
            .font(.caption)
        }
    }

    @ViewBuilder
    private func allegationDetails(_ i: Int) -> some View {
        DisclosureGroup(CaseContextText.text("slice.ui.hr.details", "Facts, evidence and treatment")) {
            VStack(alignment: .leading, spacing: 4) {
                TextField(CaseContextText.text("slice.ui.hr.parties", "Concerns (people, separated by ;)"), text: Binding(
                    get: { (record.allegations[i].parties ?? []).joined(separator: "; ") },
                    set: { record.allegations[i].parties = $0.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }))
                TextField(CaseContextText.text("slice.hr.treatment", "Respondent's treatment"), text: field(i, \.respondentTreatment))
                TextField(CaseContextText.text("slice.ui.hr.established", "Facts established (one per line)"), text: lines(i, \.establishedFacts), axis: .vertical).lineLimit(1...4)
                TextField(CaseContextText.text("slice.ui.hr.unestablished", "Facts not established (one per line)"), text: lines(i, \.unestablishedFacts), axis: .vertical).lineLimit(1...4)
                TextField(CaseContextText.text("slice.hr.mitigation", "Mitigating circumstances"), text: field(i, \.mitigation))
                TextField(CaseContextText.text("slice.ui.hr.evidence", "Evidence relied on (one per line)"), text: lines(i, \.evidenceRefs), axis: .vertical).lineLimit(1...4)
            }
            .font(.caption)
        }
    }

    private var witnessesBox: some View {
        SliceBox(title: CaseContextText.text("slice.hr.witnesses", "Witnesses")) {
            ForEach(record.witnesses ?? []) { w in
                Text(w.name + " — " + record.numbers(w.allegationIDs) + " — " + w.summary).font(.caption)
            }
            HStack {
                TextField(CaseContextText.text("slice.ui.hr.witness", "Witness"), text: $witnessName).frame(maxWidth: 180)
                TextField(CaseContextText.text("slice.ui.hr.witnessSaid", "What their evidence was"), text: $witnessSummary)
            }
            HStack {
                ForEach(Array(record.allegations.enumerated()), id: \.element.id) { n, a in
                    Toggle(String(n + 1), isOn: Binding(get: { witnessFor.contains(a.id) }, set: { on in if on { witnessFor.insert(a.id) } else { witnessFor.remove(a.id) } }))   // l10n-exempt: an allegation's number
                        .toggleStyle(.platformCheckbox).font(.caption)
                }
                Button(CaseContextText.text("slice.ui.add", "Add")) {
                    let ids = record.allegations.map(\.id).filter { witnessFor.contains($0) }
                    record.witnesses = (record.witnesses ?? []) + [WIWitnessNote(name: witnessName, allegationIDs: ids, summary: witnessSummary)]
                    witnessName = ""; witnessSummary = ""; witnessFor = []
                }
                .disabled(reason: blank(witnessName) || witnessFor.isEmpty ? CaseContextText.text("slice.ui.hr.witnessFirst", "Name the witness and the allegations their evidence concerns.") : nil)
            }
        }
    }

    private func eventDetail(_ e: WIProcessEvent) -> String {
        var parts: [String] = []
        if e.recordedBy != e.person {
            let recorder = e.recordedBy
            parts.append(String(localized: "recorded by \(recorder)", bundle: L10n.bundle, comment: "A process event: who recorded it."))
        }
        if let a = e.authorityEvidence {
            parts.append(String(localized: "evidence of authority: \(a)", bundle: L10n.bundle, comment: "A process event: the evidence that the person had authority."))
        }
        parts.append(e.summary)
        return parts.joined(separator: " — ")
    }

    private var events: some View {
        SliceBox(title: CaseContextText.text("slice.hr.process", "Process")) {
            ForEach(record.events) { e in
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: "\(kindLabel(e.kind)) \(e.person)").font(.callout.weight(.medium))   // l10n-exempt: a translated label and a name
                    Text(eventDetail(e))
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
            Picker(CaseContextText.text("slice.ui.hr.event", "Event"), selection: $eventKind) {
                Text(kindLabel(.reportDelivered)).tag(WIProcessEvent.Kind.reportDelivered)
                Text(kindLabel(.hearingDecision)).tag(WIProcessEvent.Kind.hearingDecision)
                Text(kindLabel(.appealLodged)).tag(WIProcessEvent.Kind.appealLodged)
                Text(kindLabel(.appealReview)).tag(WIProcessEvent.Kind.appealReview)
            }
            .frame(maxWidth: 360)
            HStack {
                TextField(eventKind == .reportDelivered ? CaseContextText.text("slice.ui.hr.recipient", "Report recipient")
                          : eventKind == .hearingDecision ? CaseContextText.text("slice.ui.hr.decisionMaker", "Decision-maker")
                          : eventKind == .appealLodged ? CaseContextText.text("slice.ui.hr.appellant", "Appellant")
                          : CaseContextText.text("slice.ui.hr.appealReviewer", "Appeal reviewer"), text: $person)
                Text(CaseContextText.text("slice.ui.recordedBy", "Recorded by")).foregroundStyle(.secondary)
                TextField(CaseContextText.text("slice.ui.recordedBy", "Recorded by"), text: $recordedBy).frame(maxWidth: 200)
            }
            if eventKind == .hearingDecision || eventKind == .appealReview {
                TextField(CaseContextText.text("slice.ui.hr.independence", "Their independence (and any permitted exception relied on)"), text: $independence)
            }
            if (eventKind == .hearingDecision || eventKind == .appealReview) && person.trimmingCharacters(in: .whitespaces).lowercased() != recordedBy.trimmingCharacters(in: .whitespaces).lowercased() {
                TextField(CaseContextText.text("slice.ui.authority", "Evidence of their authority (a minute, a delegation letter…)"), text: $authority)
            }
            HStack {
                TextField(CaseContextText.text("slice.ui.hr.summary", "What was delivered or decided"), text: $summary)
                Button(CaseContextText.text("slice.ui.hr.record", "Record event")) {
                    do {
                        _ = try record.add(eventKind, person: person, recordedBy: recordedBy, authorityEvidence: clean(authority), summary: summary,
                                           independence: clean(independence))
                        person = ""; authority = ""; summary = ""; independence = ""
                    } catch { act.fail(error) }
                }
            }
        }
    }

    private func termLine(_ t: WITermBinding) -> String {
        let term = t.localTerm
        let line: String
        if let c = t.concept {
            let concept = c.label
            line = String(localized: "“\(term)”: same meaning as \(concept)", bundle: L10n.bundle,
                          comment: "A workplace term. Arguments: the organisation's own term, the standard concept it means.")
        } else {
            line = String(localized: "“\(term)”: kept as a local term (meaning differs)", bundle: L10n.bundle,
                          comment: "A workplace term kept apart from the standard concepts. Argument: the organisation's own term.")
        }
        guard !t.note.isEmpty else { return line }
        return "\(line) — \(t.note)"
    }

    private var terms: some View {
        SliceBox(title: CaseContextText.text("slice.hr.terms", "Local terms")) {
            ForEach(Array(record.terms.enumerated()), id: \.offset) { _, t in
                Text(termLine(t)).font(.caption)
            }
            HStack {
                TextField(CaseContextText.text("slice.ui.hr.term", "Local term"), text: $term).frame(maxWidth: 200)
                Picker(CaseContextText.text("slice.ui.hr.concept", "Means"), selection: $concept) {
                    ForEach(WIConcept.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .frame(maxWidth: 240)
                Toggle(CaseContextText.text("slice.ui.hr.match", "The meanings match"), isOn: $meaningsMatch)
            }
            HStack {
                TextField(CaseContextText.text("slice.ui.hr.termNote", "Note"), text: $termNote)
                Button(CaseContextText.text("slice.ui.add", "Add")) {
                    record.terms.append(WITermBinding(localTerm: term.trimmingCharacters(in: .whitespaces), concept: concept, meaningsMatch: meaningsMatch, note: termNote))
                    term = ""; termNote = ""; meaningsMatch = false
                }
                .disabled(reason: blank(term) ? CaseContextText.text("slice.ui.hr.termFirst", "Type the local term.") : nil)
            }
        }
    }
}

// MARK: - 4 Forensic accountant — exception rows → open source → pairing / reversal → recalculated totals per currency

struct ForensicSliceEditor: View {
    @Binding var record: ForensicScheduleRecord
    let act: SliceActions
    @Environment(AppState.self) private var appState
    @State private var date = ""
    @State private var payee = ""
    @State private var amount = ""
    @State private var currency = ""
    @State private var sourceRef = ""
    @State private var currencyFix: [UUID: String] = [:]
    /// Form standards §A3 — how a reversal in another currency is treated, typed before choosing "Reversal of…".
    @State private var treatment: [UUID: String] = [:]
    @State private var showingSource: FAScheduleLine?
    @State private var openingSource: CaseMoneySourceTarget?
    /// CS5 follow-up — the case's documents, to tie a line with only a written reference to one ("Link to a document…").
    @State private var documents: [CaseMoneyDocument] = []
    // Form standards §B4 — the workpaper's fields.
    @State private var account = ""
    @State private var counterAccount = ""
    @State private var page = ""
    @State private var opinionText = ""
    @State private var opinionExhibits = ""
    @State private var instructedBy = ""
    @State private var instructions = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            schedule
            totals
            addLine
            workpaper
            expert
        }
        .sheet(item: $openingSource) { t in CaseMoneySourceSheet(target: t) { openingSource = nil }.environment(appState) }
        .task(id: act.caseID) {
            guard let file = appState.caseFiles?.file else { return }
            do { documents = try await file.moneyCaseDocuments(caseID: act.caseID) } catch {
                KalsmritikoshLog.ui.error("Case documents not read for the schedule: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private var exceptions: [FAScheduleException] { record.exceptions }

    private var schedule: some View {
        SliceBox(title: CaseContextText.text("slice.fa.title", "Schedule of movements")) {
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
                GridRow {
                    Text(CaseContextText.text("slice.fa.col.date", "Date"))
                    Text(CaseContextText.text("slice.fa.col.payee", "Payee"))
                    Text(CaseContextText.text("slice.fa.col.written", "As written"))
                    Text(CaseContextText.text("slice.fa.col.value", "Value"))
                    Text(CaseContextText.text("slice.fa.col.source", "Source"))
                    Text(CaseContextText.text("slice.ui.fa.link", "Paired or reversed"))
                    Text(CaseContextText.text("slice.ui.fa.pairing", "Pairing expected"))
                    Text(CaseContextText.text("slice.fa.col.inTotal", "In selected total"))
                }
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(record.lines) { l in
                    GridRow {
                        Text(l.date)
                        Text(l.payee)
                        Text(l.amountAsWritten).textSelection(.enabled)
                        Text(value(l)).foregroundStyle(exceptions.contains { $0.lineID == l.id && $0.isCurrencyProblem } ? Color.orange : Color.primary)
                        Text(l.sourceRef).lineLimit(1)
                        Text(link(l)).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        Toggle(CaseContextText.text("slice.ui.fa.pairing", "Pairing expected"), isOn: Binding(
                            get: { record.expectsPairing.contains(l.id) },
                            set: { if $0 { record.expectsPairing.insert(l.id) } else { record.expectsPairing.remove(l.id) } }))
                            .labelsHidden().toggleStyle(.platformCheckbox)
                        Text(ForensicScheduleRecord.inclusionCell(record.status(of: l))).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                    }
                    .font(.callout)
                    ForEach(exceptions.filter { $0.lineID == l.id }, id: \.lineID) { e in
                        GridRow { exceptionRow(l, e).gridCellColumns(8) }
                    }
                }
            }
            if record.lines.isEmpty { Text(CaseContextText.text("slice.ui.fa.empty", "Add the movements from the statements below.")).font(.caption).foregroundStyle(.secondary) }
        }
    }

    /// The line's pairing or reversal, in words (whether it is in the selected totals is the last column).
    private func link(_ l: FAScheduleLine) -> String {
        func name(_ id: UUID) -> String { record.lines.first { $0.id == id }.map { "\($0.date) \($0.payee)" } ?? "—" }
        if let o = l.reversalOf {
            let other = name(o)
            return String(localized: "reverses \(other)", bundle: L10n.bundle, comment: "A schedule line reverses another line. Argument: that line's date and payee.")
        }
        if let r = record.lines.first(where: { $0.reversalOf == l.id }) {
            let other = name(r.id)
            return String(localized: "reversed by \(other)", bundle: L10n.bundle, comment: "A schedule line is reversed by another line. Argument: that line's date and payee.")
        }
        if let p = l.pairedWith {
            let other = name(p)
            return String(localized: "paired with \(other)", bundle: L10n.bundle, comment: "A schedule line is paired with another line. Argument: that line's date and payee.")
        }
        return ""
    }

    /// Owner 2026-12-18 — the case's number conventions (its country's grouping and decimal mark); currencies as recorded.
    private var caseLocale: Locale { CaseConventions.locale(caseID: act.caseID) }

    private func value(_ l: FAScheduleLine) -> String {
        if let r = l.reading, !l.currency.isEmpty { return "\(l.currency) " + ForensicScheduleRecord.format(r.value, currency: l.currency, locale: caseLocale) }
        return "—"
    }

    private func exceptionRow(_ l: FAScheduleLine, _ e: FAScheduleException) -> some View {
        let others = record.lines.filter { $0.id != l.id }
        return HStack(spacing: 8) {
            Label(e.label, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange)
            Spacer(minLength: 4)
            Button(CaseContextText.text("slice.ui.fa.openSource", "Open source")) { openSource(l) }
                .controlSize(.small)
                .popover(item: Binding(get: { showingSource?.id == l.id ? showingSource : nil }, set: { showingSource = $0 })) { line in
                    Text(String(format: CaseContextText.text("slice.ui.fa.sourceOnly", "Source as recorded: %@. It is not linked to a document of the case, so it cannot be opened here."), line.sourceRef))
                        .font(.callout).padding(12).frame(width: 320).fixedSize(horizontal: false, vertical: true)
                }
            if l.sourceVersionID == nil {
                // CS5 follow-up — tie the line to the case document it comes from; then Open source opens it.
                Menu(CaseContextText.text("slice.ui.fa.linkSource", "Link to a document…")) {
                    if documents.isEmpty { Text(CaseContextText.text("slice.ui.fa.noDocuments", "No documents in this case yet")) }
                    ForEach(documents) { d in Button { linkSource(l.id, d.id) } label: { Text(verbatim: d.name) } }   // l10n-exempt: the document's own name
                }
                .fixedSize().controlSize(.small)
                .help(CaseContextText.text("slice.ui.fa.linkSource.help", "Ties this line to the case document it was read from, so Open source opens it. The source as written is kept."))
            }
            Menu(CaseContextText.text("slice.ui.fa.pair", "Pair with…")) {
                ForEach(others) { o in Button { resolve(l.id, pair: o.id) } label: { Text(verbatim: "\(o.date) \(o.payee) \(o.amountAsWritten)") } }   // l10n-exempt: the record's own date, payee and amount
            }
            .fixedSize().controlSize(.small)
            Menu(CaseContextText.text("slice.ui.fa.reversal", "Reversal of…")) {
                ForEach(others) { o in Button { resolve(l.id, reversal: o.id) } label: { Text(verbatim: "\(o.date) \(o.payee) \(o.amountAsWritten)") } }   // l10n-exempt: the record's own date, payee and amount
            }
            .fixedSize().controlSize(.small)
            TextField(CaseContextText.text("slice.ui.fa.treatment", "Currency treatment (a reversal in another currency)"),
                      text: Binding(get: { treatment[l.id] ?? "" }, set: { treatment[l.id] = $0 }))
                .frame(width: 220).controlSize(.small)
                .help(CaseContextText.text("slice.ui.fa.treatment.help", "Only for a reversal in another currency than the movement it reverses: say how the difference is treated. Each line then stays in its own currency."))
            if e.isCurrencyProblem {
                TextField(CaseContextText.text("slice.ui.fa.currency", "Currency the source states"), text: Binding(get: { currencyFix[l.id] ?? "" }, set: { currencyFix[l.id] = $0 }))
                    .frame(width: 190).controlSize(.small)
                Button(CaseContextText.text("slice.ui.fa.state", "Record")) { resolve(l.id, currency: currencyFix[l.id] ?? "") }
                    .controlSize(.small)
                    .disabled(reason: blank(currencyFix[l.id] ?? "") ? CaseContextText.text("slice.ui.fa.currencyFirst", "Type the currency the source states.") : nil)
            }
        }
        .padding(6)
        .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
    }

    private func openSource(_ l: FAScheduleLine) {
        guard let v = l.sourceVersionID else { showingSource = l; return }
        Task {
            guard let file = appState.caseFiles?.file else { return }
            do {
                guard let object = try await file.moneySourceObjectID(caseID: act.caseID, sourceVersionID: v) else { showingSource = l; return }
                openingSource = CaseMoneySourceTarget(objectID: object, sourceVersionID: v, quote: l.amountAsWritten, blockID: nil)
            } catch {
                KalsmritikoshLog.ui.error("Schedule source not opened: \(error.localizedDescription, privacy: .public)")
                act.fail(error)
            }
        }
    }

    private func linkSource(_ id: UUID, _ version: UUID) {
        do {
            try record.linkSource(lineID: id, sourceVersionID: version, caseDocuments: Set(documents.map(\.id)))
            act.note(CaseContextText.text("slice.ui.fa.linked", "Linked to the case document; Open source opens it. Save to keep it."))
        } catch {
            KalsmritikoshLog.ui.error("Schedule line not linked: \(error.localizedDescription, privacy: .public)")
            act.fail(error)
        }
    }

    private func resolve(_ id: UUID, pair: UUID? = nil, reversal: UUID? = nil, currency: String? = nil) {
        let wasApproved = record.isApproved
        do {
            try record.resolve(lineID: id, pairWith: pair, reversalOf: reversal, statedCurrency: currency.flatMap(clean),
                               crossCurrencyTreatment: reversal == nil ? nil : treatment[id])
            currencyFix[id] = nil
            act.note(wasApproved ? CaseContextText.text("slice.fa.invalidated", "Figures changed after the review; the review no longer applies.")
                                 : CaseContextText.text("slice.ui.fa.recalculated", "Resolved; the totals are recalculated. Save to keep it."))
        } catch { act.fail(error) }
    }

    private var totals: some View {
        SliceBox(title: CaseContextText.text("slice.fa.totals", "Totals by currency")) {
            let t = record.totals.sorted { $0.key < $1.key }
            if t.isEmpty { Text(CaseContextText.text("slice.ui.fa.noTotals", "No amount can be totalled yet: each needs a readable value and a stated currency.")).font(.caption).foregroundStyle(.secondary) }
            ForEach(t, id: \.key) { c, v in
                HStack { Text(c).font(.callout.monospaced()); Text(ForensicScheduleRecord.format(v, currency: c, locale: caseLocale)).font(.callout.monospacedDigit()) }
                    .accessibilityElement(children: .combine)
            }
            let unresolved = record.unresolvedTotals.sorted { $0.key < $1.key }
            if !unresolved.isEmpty {
                Text(CaseContextText.text("slice.fa.unresolvedTotals", "Unresolved subtotal (not in the selected totals)")).font(.caption.weight(.semibold))
                ForEach(unresolved, id: \.key) { c, v in
                    HStack { Text(c).font(.callout.monospaced()); Text(ForensicScheduleRecord.format(v, currency: c, locale: caseLocale)).font(.callout.monospacedDigit()) }
                        .foregroundStyle(.orange)
                        .accessibilityElement(children: .combine)
                }
            }
            if let banner = record.banner {
                Text(banner).font(.caption).foregroundStyle(.orange)
            }
        }
    }

    private var addLine: some View {
        DisclosureGroup(CaseContextText.text("slice.ui.fa.add", "Add a movement")) {
            HStack {
                TextField(CaseContextText.text("slice.fa.col.date", "Date"), text: $date).frame(width: 110)
                TextField(CaseContextText.text("slice.fa.col.payee", "Payee"), text: $payee)
                TextField(CaseContextText.text("slice.ui.fa.amount", "Amount as written"), text: $amount).frame(width: 150)
                TextField(CaseContextText.text("slice.ui.fa.statedCurrency", "Currency stated (if any)"), text: $currency).frame(width: 150)
            }
            HStack {
                TextField(CaseContextText.text("slice.ui.fa.account", "Account"), text: $account).frame(width: 150)
                TextField(CaseContextText.text("slice.ui.fa.counter", "Counter-account"), text: $counterAccount).frame(width: 150)
                TextField(CaseContextText.text("slice.ui.fa.page", "Page"), text: $page).frame(width: 80)
            }
            HStack {
                TextField(CaseContextText.text("slice.ui.fa.sourceRef", "Where it is written (statement, page)"), text: $sourceRef)
                Button(CaseContextText.text("slice.ui.add", "Add")) {
                    var l = FAScheduleLine(date: date, payee: payee, amountAsWritten: amount, statedCurrency: clean(currency), sourceRef: sourceRef)
                    l.account = clean(account); l.counterAccount = clean(counterAccount); l.sourcePage = clean(page)
                    record.lines.append(l)
                    record.assignRowIDs()
                    record.reviewedTotals = nil
                    date = ""; payee = ""; amount = ""; currency = ""; sourceRef = ""; account = ""; counterAccount = ""; page = ""
                }
                .disabled(reason: blank(amount) || blank(sourceRef) ? CaseContextText.text("slice.ui.fa.amountFirst", "Type the amount as written and where it is written.") : nil)
            }
        }
    }

    // MARK: Form standards §B4 — schedule number, sign convention, sign-off, conclusions, the commissioned expert report

    private func signOff(_ kp: WritableKeyPath<ForensicScheduleRecord, FASignOff?>, evidence: Bool) -> Binding<String> {
        Binding(get: { evidence ? (record[keyPath: kp]?.signatureEvidence ?? "") : (record[keyPath: kp]?.typedName ?? "") }, set: { v in
            var so = record[keyPath: kp] ?? FASignOff(typedName: "")
            if evidence { so.signatureEvidence = v.isEmpty ? nil : v } else { so.typedName = v }
            so.at = Date()
            record[keyPath: kp] = so.typedName.isEmpty && so.signatureEvidence == nil ? nil : so
        })
    }

    private var workpaper: some View {
        DisclosureGroup(CaseContextText.text("slice.ui.fa.workpaper", "Workpaper: number, sign-off, conclusions")) {
            VStack(alignment: .leading, spacing: 6) {
                TextField(CaseContextText.text("slice.fa.scheduleNo", "Schedule no."), text: Binding(get: { record.scheduleNumber ?? "" }, set: { record.scheduleNumber = $0.isEmpty ? nil : $0 }))
                Picker(CaseContextText.text("slice.fa.sign", "Sign convention"), selection: $record.signConvention) {
                    Text(CaseContextText.text("slice.fa.sign.none", "Sign convention not stated — debit and credit are not shown")).tag(FASignConvention?.none)
                    ForEach(FASignConvention.allCases, id: \.self) { Text($0.label).tag(FASignConvention?.some($0)) }
                }
                HStack {
                    TextField(CaseContextText.text("slice.fa.preparer", "Prepared by"), text: signOff(\.preparedBy, evidence: false))
                    TextField(CaseContextText.text("slice.ui.fa.sigEvidence", "Signature evidence (empty: not signed)"), text: signOff(\.preparedBy, evidence: true))
                }
                HStack {
                    TextField(CaseContextText.text("slice.fa.reviewer", "Reviewed by"), text: signOff(\.reviewSignOff, evidence: false))
                    TextField(CaseContextText.text("slice.ui.fa.sigEvidence", "Signature evidence (empty: not signed)"), text: signOff(\.reviewSignOff, evidence: true))
                }
                ForEach(record.invalidatedReviews ?? [], id: \.at) { r in
                    Text(String(format: CaseContextText.text("slice.fa.reviewInvalidated", "Review by %1$@ of %2$@ invalidated: the pairing or a reversal changed afterwards."),
                                r.typedName, ProcedureOutputService.day(r.at))).font(.caption).foregroundStyle(.orange)
                }
                ForEach(record.opinions ?? []) { o in Text(o.text + " — " + o.exhibits.joined(separator: ", ")).font(.caption) }
                HStack {
                    TextField(CaseContextText.text("slice.ui.fa.conclusion", "Conclusion"), text: $opinionText)
                    TextField(CaseContextText.text("slice.ui.fa.exhibits", "Rows or records it rests on (R1; R2; …)"), text: $opinionExhibits)
                    Button(CaseContextText.text("slice.ui.add", "Add")) {
                        do {
                            try record.addOpinion(opinionText, exhibits: opinionExhibits.split(separator: ";").map(String.init))
                            opinionText = ""; opinionExhibits = ""
                        } catch { act.fail(error) }
                    }
                }
            }
            .font(.caption)
        }
    }

    private func expertText(_ kp: WritableKeyPath<FAExpertEngagement, String>) -> Binding<String> {
        Binding(get: { record.expertEngagement?[keyPath: kp] ?? "" }, set: { record.expertEngagement?[keyPath: kp] = $0 })
    }

    private func expertOptional(_ kp: WritableKeyPath<FAExpertEngagement, String?>) -> Binding<String> {
        Binding(get: { record.expertEngagement?[keyPath: kp] ?? "" }, set: { record.expertEngagement?[keyPath: kp] = $0.isEmpty ? nil : $0 })
    }

    private func expertList(_ kp: WritableKeyPath<FAExpertEngagement, [String]>) -> Binding<String> {
        Binding(get: { (record.expertEngagement?[keyPath: kp] ?? []).joined(separator: "\n") },
                set: { record.expertEngagement?[keyPath: kp] = $0.split(separator: "\n").map(String.init) })
    }

    private func expertFlag(_ kp: WritableKeyPath<FAExpertEngagement, Bool>) -> Binding<Bool> {
        Binding(get: { record.expertEngagement?[keyPath: kp] ?? false }, set: { record.expertEngagement?[keyPath: kp] = $0 })
    }

    private func expertSignature(_ evidence: Bool) -> Binding<String> {
        Binding(get: { evidence ? (record.expertEngagement?.signature?.signatureEvidence ?? "") : (record.expertEngagement?.signature?.typedName ?? "") }, set: { v in
            var so = record.expertEngagement?.signature ?? FASignOff(typedName: "")
            if evidence { so.signatureEvidence = v.isEmpty ? nil : v } else { so.typedName = v }
            record.expertEngagement?.signature = so
        })
    }

    @ViewBuilder
    private var expert: some View {
        DisclosureGroup(CaseContextText.text("slice.fa.expert.title", "Expert report")) {
            VStack(alignment: .leading, spacing: 4) {
                if record.expertEngagement == nil {
                    Text(CaseContextText.text("slice.ui.fa.expertNote", "Only when you are commissioned as an expert. The ordinary workpaper never carries an expert's declaration.")).foregroundStyle(.secondary)
                    TextField(CaseContextText.text("slice.fa.expert.instructedBy", "Instructed by"), text: $instructedBy)
                    TextField(CaseContextText.text("slice.ui.fa.letter", "Letter of instruction"), text: $instructions)
                    HStack {
                        Button(CaseContextText.text("slice.ui.fa.commissionEW", "Commissioned: England and Wales, CPR Part 35")) { commission(.englandWalesPart35) }
                        Button(CaseContextText.text("slice.ui.fa.commissionOther", "Commissioned: another forum")) { commission(.other) }
                    }
                } else {
                    PrescribedFormRegionNote(caseID: act.caseID, templateID: "fa.expertReport", followsPrescribed: record.followsPrescribedForm("fa.expertReport"))
                    TextField(CaseContextText.text("slice.fa.expert.toCourt", "Addressed to the court"), text: expertOptional(\.court))
                    TextField(CaseContextText.text("slice.fa.expert.q", "The expert's qualifications"), text: expertText(\.expertQualifications), axis: .vertical).lineLimit(1...3)
                    TextField(CaseContextText.text("slice.fa.expert.material", "Literature and other material relied on"), text: expertList(\.materialRelied), axis: .vertical).lineLimit(1...3)
                    TextField(CaseContextText.text("slice.fa.expert.instructions", "The substance of the material facts and instructions"), text: expertText(\.factsAndInstructions), axis: .vertical).lineLimit(1...4)
                    TextField(CaseContextText.text("slice.fa.expert.own", "Facts within the expert's own knowledge"), text: expertList(\.ownKnowledge), axis: .vertical).lineLimit(1...3)
                    TextField(CaseContextText.text("slice.fa.expert.assumptions", "Facts assumed or relied on, not within the expert's own knowledge"), text: expertList(\.assumptions), axis: .vertical).lineLimit(1...3)
                    TextField(CaseContextText.text("slice.fa.expert.range", "Range of opinion"), text: expertOptional(\.rangeOfOpinion), axis: .vertical).lineLimit(1...3)
                    TextField(CaseContextText.text("slice.fa.expert.reasons", "Reasons for the expert's own opinion"), text: expertOptional(\.reasonsForOwnOpinion), axis: .vertical).lineLimit(1...3)
                    TextField(CaseContextText.text("slice.fa.expert.summary", "Summary of conclusions"), text: expertText(\.conclusionsSummary), axis: .vertical).lineLimit(1...3)
                    TextField(CaseContextText.text("slice.fa.expert.qualification", "Qualification of the opinion"), text: expertOptional(\.qualificationOfOpinion), axis: .vertical).lineLimit(1...3)
                    Toggle(CaseContextText.text("slice.ui.fa.duty", "The expert confirms the statement of duty"), isOn: expertFlag(\.dutyConfirmed))
                    Toggle(CaseContextText.text("slice.ui.fa.truth", "The expert confirms the statement of truth"), isOn: expertFlag(\.truthConfirmed))
                    HStack {
                        TextField(CaseContextText.text("slice.fa.expert.signature", "Expert"), text: expertSignature(false))
                        TextField(CaseContextText.text("slice.ui.fa.sigEvidence", "Signature evidence (empty: not signed)"), text: expertSignature(true))
                    }
                }
            }
            .font(.caption)
        }
    }

    private func commission(_ forum: FAExpertForum) {
        do { try record.commissionExpert(forum: forum, instructedBy: instructedBy, instructionsReference: instructions); instructedBy = ""; instructions = "" }
        catch { act.fail(error) }
    }
}

// MARK: - 5 Insurance SIU — referral fields, searches by kind, indicator review, SIU closure apart from the claim

struct SIUSliceEditor: View {
    @Binding var record: SIUReferralRecord
    let act: SliceActions
    @State private var kind: SIUSearchKind = .localRecords
    @State private var source = ""
    @State private var authority = ""
    @State private var date = ""
    @State private var result = ""
    @State private var claimRef = ""
    @State private var foundBy: UUID?
    @State private var claimStatus = ""
    @State private var disposition: SIUDisposition = .returnToClaims
    // Form standards §B5 — the submission worksheet and its filing.
    @State private var ack = ""
    @State private var ackEvidence = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            referral
            searches
            priorClaims
            closure
            submissionBox
        }
    }

    // MARK: Form standards §B5 — the jurisdiction's submission worksheet, its versioned deadline and its evidenced filing

    private func sub(_ kp: WritableKeyPath<SIUSubmission, String>) -> Binding<String> {
        Binding(get: { record.submission?[keyPath: kp] ?? "" }, set: { record.submission?[keyPath: kp] = $0 })
    }

    private func deadline(_ kp: WritableKeyPath<SIUFilingDeadline, String>) -> Binding<String> {
        Binding(get: { record.submission?.deadline?[keyPath: kp] ?? "" }, set: { v in
            var d = record.submission?.deadline ?? SIUFilingDeadline(dueDate: "", rule: "", authority: "", version: "", enteredBy: act.actor)
            d[keyPath: kp] = v
            record.submission?.deadline = d
        })
    }

    private var submissionBox: some View {
        SliceBox(title: CaseContextText.text("slice.siu.ws.title", "Referral submission worksheet")) {
            Picker(CaseContextText.text("slice.siu.ws.form", "Form"), selection: Binding(get: { record.submission?.form }, set: { f in
                if let f { if record.submission == nil { record.submission = SIUSubmission(form: f) } else { record.submission?.form = f } }
            })) {
                Text(CaseContextText.text("slice.ui.choose", "Choose…")).tag(SIUSubmissionForm?.none)
                ForEach(SIUSubmissionForm.allCases, id: \.self) { Text($0.label).tag(SIUSubmissionForm?.some($0)) }
            }
            .frame(maxWidth: 520)
            PrescribedFormRegionNote(caseID: act.caseID, templateID: "siu.submission", followsPrescribed: record.followsPrescribedForm("siu.submission"))
            if let current = record.submission {
                VStack(alignment: .leading, spacing: 4) {
                    TextField(CaseContextText.text("slice.siu.ws.g1", "Source of the allegation"), text: sub(\.allegationSource), axis: .vertical).lineLimit(1...3)
                    HStack {
                        TextField(CaseContextText.text("slice.ui.siu.misrep", "Alleged misrepresentation"), text: sub(\.allegedMisrepresentation))
                        TextField(CaseContextText.text("slice.siu.ws.by", "attributed to"), text: sub(\.attributedTo))
                    }
                    TextField(CaseContextText.text("slice.siu.ws.g3", "Material effect on the claim"), text: sub(\.materialEffect))
                    TextField(CaseContextText.text("slice.siu.ws.g4", "Witnesses and documentation"), text: sub(\.witnessesAndDocuments))
                    TextField(CaseContextText.text("slice.siu.ws.competing", "Competing explanation"), text: sub(\.competingExplanation))
                    Picker(CaseContextText.text("slice.siu.ws.g5", "Whether the investigation is complete"), selection: Binding(get: { record.submission?.investigationComplete }, set: { record.submission?.investigationComplete = $0 })) {
                        Text(CaseContextText.text("slice.siu.notAnswered", "not answered yet")).tag(Bool?.none)
                        Text(CaseContextText.text("slice.siu.ws.complete", "The investigation is complete.")).tag(Bool?.some(true))
                        Text(CaseContextText.text("slice.siu.ws.incomplete", "The investigation is not complete.")).tag(Bool?.some(false))
                    }
                    HStack {
                        TextField(CaseContextText.text("slice.siu.ws.contact", "Reporting contact"), text: sub(\.reportingContact))
                        TextField(CaseContextText.text("slice.siu.ws.review", "Review date"), text: sub(\.reviewDate)).frame(width: 140)
                    }
                    Text(CaseContextText.text("slice.siu.ws.deadline", "Filing deadline")).font(.caption.weight(.semibold))
                    HStack {
                        TextField(CaseContextText.text("slice.ui.siu.due", "Due date"), text: deadline(\.dueDate)).frame(width: 120)
                        TextField(CaseContextText.text("slice.ui.siu.rule", "Rule"), text: deadline(\.rule))
                        TextField(CaseContextText.text("slice.ui.siu.authority", "Authority"), text: deadline(\.authority))
                        TextField(CaseContextText.text("slice.ui.siu.version", "Version"), text: deadline(\.version)).frame(width: 110)
                    }
                    Text(SIUSubmissionText.filingLine(current)).font(.caption.weight(.semibold)).foregroundStyle(current.isFiled ? .green : .orange)
                    if !current.isFiled {
                        HStack {
                            TextField(CaseContextText.text("slice.ui.siu.ack", "Acknowledgment or case number"), text: $ack)
                            TextField(CaseContextText.text("slice.ui.siu.ackEvidence", "Evidence of it (confirmation email, portal receipt)"), text: $ackEvidence)
                            Button(CaseContextText.text("slice.ui.siu.recordFiling", "Record the submission")) {
                                do { try record.submission?.recordFiling(acknowledgment: ack, evidence: ackEvidence, by: act.actor); ack = ""; ackEvidence = "" }
                                catch { act.fail(error) }
                            }
                        }
                    }
                }
                .font(.caption)
            }
        }
    }

    private func text(_ kp: WritableKeyPath<SIUReferralOrigin, String>) -> Binding<String> {
        Binding(get: { record.origin[keyPath: kp] }, set: { record.origin[keyPath: kp] = $0 })
    }
    private func optional(_ kp: WritableKeyPath<SIUReferralOrigin, String?>) -> Binding<String> {
        Binding(get: { record.origin[keyPath: kp] ?? "" }, set: { record.origin[keyPath: kp] = clean($0) })
    }

    private var referral: some View {
        SliceBox(title: CaseContextText.text("slice.ui.siu.referral", "Referral")) {
            SliceField(CaseContextText.text("slice.siu.claim", "Claim"), text: $record.claimNumber)
            SliceField(CaseContextText.text("slice.siu.date", "Referral date"), text: text(\.referredOn))
            SliceField(CaseContextText.text("slice.siu.handler", "Referred by (claims handler)"), text: text(\.originatingHandler))
            SliceField(CaseContextText.text("slice.siu.external", "External report source"), text: optional(\.externalReportSource))
            SliceField(CaseContextText.text("slice.siu.scope", "Scope"), text: text(\.scope))
            SliceField(CaseContextText.text("slice.siu.response", "SIU response"), text: optional(\.response))
        }
    }

    /// One logged search: its source, the authority it was made under (if any), its date and result.
    private static func searchLine(_ s: SIUSearch) -> String {
        let source = s.source, date = s.date, result = s.result
        guard let authority = s.authority else { return "\(source) — \(date) — \(result)" }
        return String(localized: "\(source) (under \(authority)) — \(date) — \(result)", bundle: L10n.bundle,
                      comment: "A logged search. Arguments: the source searched, the authority it was made under, its date, its result.")
    }

    private var searches: some View {
        SliceBox(title: CaseContextText.text("slice.siu.searches", "Searches")) {
            ForEach([SIUSearchKind.localRecords, .suppliedExternalReport, .authorizedExternalSearch], id: \.self) { k in
                let of = record.searches.filter { $0.kind == k }
                if !of.isEmpty {
                    Text(k.label).font(.caption.weight(.semibold))
                    ForEach(of) { s in
                        Text(Self.searchLine(s))
                            .font(.caption).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Picker(CaseContextText.text("slice.ui.siu.kind", "Kind of search"), selection: $kind) {
                ForEach([SIUSearchKind.localRecords, .suppliedExternalReport, .authorizedExternalSearch], id: \.self) { Text($0.label).tag($0) }
            }
            .frame(maxWidth: 480)
            HStack {
                TextField(CaseContextText.text("slice.ui.siu.source", "Searched where / supplied by"), text: $source)
                TextField(CaseContextText.text("slice.ui.date", "Date"), text: $date).frame(width: 120)
            }
            if kind == .authorizedExternalSearch {
                TextField(CaseContextText.text("slice.ui.siu.authority", "The authority it is made under (required)"), text: $authority)
            }
            HStack {
                TextField(CaseContextText.text("slice.ui.siu.result", "What it found"), text: $result)
                Button(CaseContextText.text("slice.ui.add", "Add")) {
                    do {
                        _ = try record.addSearch(kind, source: source, authority: clean(authority), date: date, result: result)
                        source = ""; authority = ""; result = ""
                    } catch { act.fail(error) }
                }
                .disabled(reason: blank(source) ? CaseContextText.text("slice.ui.siu.sourceFirst", "Say where it was searched or who supplied it.") : nil)
            }
        }
    }

    private var priorClaims: some View {
        SliceBox(title: CaseContextText.text("slice.siu.prior", "Prior claims")) {
            ForEach(Array(record.priorClaims.enumerated()), id: \.element.id) { i, p in
                VStack(alignment: .leading, spacing: 2) {
                    Label(p.claimRef + ": " + (p.isIndicator ? CaseContextText.text("slice.siu.indicator", "unexplained — an indicator for review, not a finding")
                                                              : CaseContextText.text("slice.siu.explained", "explained")),
                          systemImage: p.isIndicator ? "flag" : "checkmark.circle")
                        .font(.callout).foregroundStyle(p.isIndicator ? .orange : .primary)
                    TextField(CaseContextText.text("slice.ui.siu.explanation", "The innocent explanation, if one is found"),
                              text: Binding(get: { record.priorClaims[i].explanation ?? "" }, set: { record.priorClaims[i].explanation = clean($0) }))
                }
            }
            HStack {
                TextField(CaseContextText.text("slice.ui.siu.claimRef", "Prior claim reference"), text: $claimRef)
                Picker(CaseContextText.text("slice.ui.siu.foundBy", "Found by"), selection: $foundBy) {
                    Text(CaseContextText.text("slice.ui.choose", "Choose…")).tag(UUID?.none)
                    ForEach(record.searches) { s in Text(s.source + " — " + s.date).tag(UUID?.some(s.id)) }
                }
                .frame(maxWidth: 260)
                Button(CaseContextText.text("slice.ui.add", "Add")) {
                    guard let f = foundBy else { return }
                    record.priorClaims.append(SIUPriorClaim(claimRef: claimRef.trimmingCharacters(in: .whitespaces), foundBy: f, explanation: nil))
                    claimRef = ""
                }
                .disabled(reason: blank(claimRef) || foundBy == nil ? CaseContextText.text("slice.ui.siu.priorFirst", "Give the claim reference and the search that found it.") : nil)
            }
        }
    }

    /// The investigation's status, and its disposition once there is one.
    private var siuStatusLine: String {
        let status: String
        if record.status == .closed {
            status = String(localized: "SIU investigation: closed", bundle: L10n.bundle, comment: "SIU referral status.")
        } else {
            status = String(localized: "SIU investigation: open", bundle: L10n.bundle, comment: "SIU referral status.")
        }
        guard let d = record.disposition else { return status }
        return "\(status) — \(record.scheme.label(d))"
    }

    private var closure: some View {
        SliceBox(title: CaseContextText.text("slice.siu.disposition", "Disposition")) {
            Text(siuStatusLine)
                .font(.callout.weight(.medium))
            if let s = record.claimStatusAsReported {
                Text(String(localized: "Claim status (from the claims system, not set by SIU): \(s)", bundle: L10n.bundle,
                            comment: "SIU referral. Argument: the claim's status as the claims system reports it.")).font(.callout)
            } else {
                HStack {
                    TextField(CaseContextText.text("slice.siu.claimStatus", "Claim status (from the claims system, not set by SIU)"), text: $claimStatus)
                    Button(CaseContextText.text("slice.ui.siu.recordStatus", "Record as reported")) { recordClaimStatus() }
                        .disabled(reason: blank(claimStatus) ? CaseContextText.text("slice.ui.siu.statusFirst", "Type the status the claims system states.") : nil)
                }
            }
            if record.status == .open {
                HStack {
                    Picker(CaseContextText.text("slice.siu.disposition", "Disposition"), selection: $disposition) {
                        ForEach(SIUDisposition.allCases, id: \.self) { Text(record.scheme.label($0)).tag($0) }
                    }
                    .frame(maxWidth: 420)
                    Button(CaseContextText.text("slice.ui.siu.close", "Close the SIU investigation")) { record.close(disposition: disposition) }
                }
                Text(CaseContextText.text("slice.ui.siu.closeNote", "Closing SIU work does not pay, deny or close the claim; its status stays as the claims system records it."))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The claim's status is the claims system's, recorded once as it reports it (the record keeps it read-only).
    private func recordClaimStatus() {
        let r = record
        var n = SIUReferralRecord(caseID: r.caseID, title: r.title, claimNumber: r.claimNumber, origin: r.origin, scheme: r.scheme,
                                  claimStatusAsReported: clean(claimStatus))
        n.id = r.id; n.searches = r.searches; n.priorClaims = r.priorClaims; n.disposition = r.disposition; n.status = r.status; n.decisions = r.decisions
        record = n
        claimStatus = ""
    }
}

// MARK: - 6 Journalist — reply → affected paragraphs with each claim's state → memo and approved public copy

struct StorySliceEditor: View {
    @Binding var story: FactCheckStory
    let act: SliceActions
    @State private var replyFrom = ""
    @State private var replyText = ""
    @State private var replyDate = ""
    @State private var replyClaims: Set<UUID> = []
    @State private var selectedReply: UUID?
    @State private var paragraph = ""
    @State private var claimWording = ""
    @State private var claimSource: UUID?
    @State private var identity = ""
    @State private var attribution = ""
    @State private var permission: SourcePermission = .onRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            replies
            if let r = selectedReply ?? story.replies.last?.id { affected(r) }
            newReply
            paragraphs
            sources
            StoryPublicationEditor(story: $story, act: act)
            Text(CaseContextText.text("slice.ui.jrn.outputs", "Issue… files the internal memo, or the public copy once the editor's approval is recorded below; a public copy that would name a protected source is refused."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var replies: some View {
        SliceBox(title: CaseContextText.text("slice.jrn.replies", "Replies")) {
            ForEach(story.replies) { r in
                Button { selectedReply = r.id } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: "\(r.from), \(r.receivedOn)").font(.callout.weight(.medium))   // l10n-exempt: a name and a date
                        Text(verbatim: "“\(r.verbatim)”")   // l10n-exempt: the reply's own words.font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .padding(4)
                .background((selectedReply ?? story.replies.last?.id) == r.id ? Color.accentColor.opacity(0.08) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                .accessibilityHint(CaseContextText.text("slice.ui.jrn.showAffected", "Shows the paragraphs this reply affects"))
            }
            if story.replies.isEmpty {
                Text(CaseContextText.text("slice.ui.jrn.noReplies", "No reply recorded. Record one below when the subject answers.")).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var newReply: some View {
        DisclosureGroup(CaseContextText.text("slice.ui.jrn.recordReply", "Record the reply")) {
          VStack(alignment: .leading, spacing: 6) {
            HStack {
                TextField(CaseContextText.text("slice.ui.jrn.from", "From"), text: $replyFrom)
                TextField(CaseContextText.text("slice.ui.date", "Date"), text: $replyDate).frame(width: 120)
            }
            TextField(CaseContextText.text("slice.ui.jrn.verbatim", "The reply, word for word"), text: $replyText, axis: .vertical).lineLimit(2...5)
            if !story.claims.isEmpty {
                Text(CaseContextText.text("slice.ui.jrn.touches", "Claims it answers")).font(.caption.weight(.semibold))
                ForEach(story.claims) { c in
                    Toggle(c.wording, isOn: Binding(get: { replyClaims.contains(c.id) }, set: { if $0 { replyClaims.insert(c.id) } else { replyClaims.remove(c.id) } }))
                        .font(.caption)
                }
            }
            Button(CaseContextText.text("slice.ui.jrn.recordReply", "Record the reply")) {
                let r = StoryReply(from: replyFrom, verbatim: replyText, claimIDs: Array(replyClaims), receivedOn: replyDate)
                story.replies.append(r)
                selectedReply = r.id
                replyFrom = ""; replyText = ""; replyDate = ""; replyClaims = []
            }
            .disabled(reason: blank(replyFrom) || blank(replyText) ? CaseContextText.text("slice.ui.jrn.replyFirst", "Say who replied and paste their words.") : nil)
          }
          .padding(.top, 4)
        }
    }

    private func affected(_ replyID: UUID) -> some View {
        SliceBox(title: CaseContextText.text("slice.ui.jrn.affected", "Paragraphs this reply affects")) {
            let hits = story.affected(by: replyID)
            if hits.isEmpty { Text(CaseContextText.text("slice.ui.jrn.noneAffected", "This reply answers no claim of the story; tick the claims it answers when you record it.")).font(.caption).foregroundStyle(.secondary) }
            ForEach(hits, id: \.paragraph.id) { hit in
                VStack(alignment: .leading, spacing: 4) {
                    Text(hit.paragraph.text).font(.callout).padding(6).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.yellow.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
                    ForEach(hit.claims) { c in claimRow(c, answered: story.replies.first { $0.id == replyID }?.claimIDs.contains(c.id) ?? false) }
                }
            }
        }
    }

    private func claimRow(_ c: StoryClaim, answered: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline) {
            if answered {
                Image(systemName: "arrowshape.turn.up.left.fill").foregroundStyle(.orange)
                    .accessibilityLabel(CaseContextText.text("slice.ui.jrn.answered", "Answered by this reply"))
            }
            Text(verbatim: "“\(c.wording)”").font(.caption).fontWeight(answered ? .semibold : .regular).fixedSize(horizontal: false, vertical: true)   // l10n-exempt: the claim's own words
            Spacer()
            Picker(CaseContextText.text("slice.ui.jrn.state", "Verification"), selection: Binding(
                get: { story.claims.first { $0.id == c.id }?.status },
                set: { s in if let s { do { try story.setStatus(claim: c.id, s) } catch { act.fail(error) } } })) {
                Text(CaseContextText.text("slice.jrn.unchecked", "not yet checked")).tag(ClaimVerification?.none)
                ForEach(ClaimVerification.allCases, id: \.self) { Text($0.label).tag(ClaimVerification?.some($0)) }
            }
            .labelsHidden().frame(width: 190)
        }
    }

    private var paragraphs: some View {
        SliceBox(title: CaseContextText.text("slice.ui.jrn.story", "Story paragraphs and their claims")) {
            ForEach(story.paragraphs) { p in
                VStack(alignment: .leading, spacing: 3) {
                    Text(p.text).font(.callout)
                    ForEach(story.claims.filter { p.claimIDs.contains($0.id) }) { c in claimRow(c) }
                }
                Divider()
            }
            TextField(CaseContextText.text("slice.ui.jrn.paragraph", "Paragraph as written"), text: $paragraph, axis: .vertical).lineLimit(1...4)
            TextField(CaseContextText.text("slice.ui.jrn.claim", "The claim in it, in the story's words"), text: $claimWording)
            HStack {
                Picker(CaseContextText.text("slice.ui.jrn.source", "Source"), selection: $claimSource) {
                    Text(CaseContextText.text("slice.ui.jrn.noSource", "No source yet")).tag(UUID?.none)
                    ForEach(story.sources) { s in Text(s.identity).tag(UUID?.some(s.id)) }
                }
                .frame(maxWidth: 300)
                Button(CaseContextText.text("slice.ui.add", "Add")) {
                    var ids: [UUID] = []
                    if !blank(claimWording) {
                        let c = StoryClaim(wording: claimWording, status: nil, sourceIDs: claimSource.map { [$0] } ?? [])
                        story.claims.append(c); ids = [c.id]
                    }
                    story.paragraphs.append(StoryParagraph(text: paragraph, claimIDs: ids))
                    paragraph = ""; claimWording = ""; claimSource = nil
                }
                .disabled(reason: blank(paragraph) ? CaseContextText.text("slice.ui.jrn.paragraphFirst", "Paste the paragraph.") : nil)
            }
        }
    }

    /// One source of the story: who they are, how they may be named, and (unless on the record) how print names them.
    private static func sourceLine(_ s: StorySource) -> String {
        let identity = s.identity, permission = s.permission.label
        guard s.permission != .onRecord else { return "\(identity) — \(permission)" }
        let attribution = s.publicAttribution
        return String(localized: "\(identity) — \(permission) — in print: \(attribution)", bundle: L10n.bundle,
                      comment: "A story's source. Arguments: who they are, how they may be named, how print names them.")
    }

    private var sources: some View {
        SliceBox(title: CaseContextText.text("slice.ui.jrn.sources", "Sources and how they may be named")) {
            ForEach(story.sources) { s in
                Text(Self.sourceLine(s))
                    .font(.caption)
            }
            HStack {
                TextField(CaseContextText.text("slice.ui.jrn.identity", "Who they are"), text: $identity)
                TextField(CaseContextText.text("slice.ui.jrn.attribution", "How print may name them"), text: $attribution)
            }
            HStack {
                Picker(CaseContextText.text("slice.ui.jrn.permission", "Agreed attribution"), selection: $permission) {
                    ForEach([SourcePermission.onRecord, .background, .confidential], id: \.self) { Text($0.label).tag($0) }
                }
                .frame(maxWidth: 380)
                Button(CaseContextText.text("slice.ui.add", "Add")) {
                    story.sources.append(StorySource(identity: identity, publicAttribution: blank(attribution) ? identity : attribution, permission: permission))
                    identity = ""; attribution = ""
                }
                .disabled(reason: blank(identity) ? CaseContextText.text("slice.ui.jrn.identityFirst", "Name the source.") : nil)
            }
        }
    }
}

// MARK: - 7 Researcher — archival route: shelf mark, folio, transcription, uncertain reading, citation, interpretation

struct ArchivalSliceEditor: View {
    @Binding var research: ArchivalResearch
    let act: SliceActions

    /// An uncertain reading: the span, its alternative readings, and the researcher's note.
    static func uncertainLine(_ u: UncertainReading) -> String {
        let span = u.span
        let alternatives = u.alternatives.joined(separator: " / ")
        let line = String(localized: "Uncertain reading: “\(span)” — \(alternatives)", bundle: L10n.bundle,
                          comment: "Archival transcription. Arguments: the uncertain span, its possible readings separated by slashes.")
        guard !u.note.isEmpty else { return line }
        return "\(line) — \(u.note)"
    }
    @State private var span: [UUID: String] = [:]
    @State private var alternatives: [UUID: String] = [:]
    @State private var note: [UUID: String] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(CaseContextText.text("slice.ui.res.route", "Archival route: a manuscript asks for its place, its reading and its citation — no screening or certainty grading."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ForEach(Array(research.items.enumerated()), id: \.element.id) { i, _ in item(i) }
            Button { research.items.append(ArchivalItem(repository: "", shelfMark: "", folio: "", transcription: "", uncertain: [], citation: "", interpretation: "")) } label: {
                Label(CaseContextText.text("slice.ui.res.add", "Record an archival source"), systemImage: "plus")
            }
            .accessibilityIdentifier("slice.res.add")
        }
    }

    private func field(_ i: Int, _ kp: WritableKeyPath<ArchivalItem, String>) -> Binding<String> {
        Binding(get: { research.items[i][keyPath: kp] }, set: { research.items[i][keyPath: kp] = $0 })
    }

    private func item(_ i: Int) -> some View {
        let it = research.items[i]
        return SliceBox(title: it.shelfMark.isEmpty ? CaseContextText.text("slice.ui.res.source", "Archival source") : "\(it.repository), \(it.shelfMark)" + (it.folio.isEmpty ? "" : ", fol. \(it.folio)")) {
            SliceField(CaseContextText.text("slice.ui.res.repository", "Repository"), text: field(i, \.repository))
            SliceField(CaseContextText.text("slice.ui.res.shelfMark", "Shelf mark"), text: field(i, \.shelfMark))
            SliceField(CaseContextText.text("slice.ui.res.folio", "Folio"), text: field(i, \.folio))
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(CaseContextText.text("slice.res.transcription", "Transcription")).font(.caption.weight(.semibold))
                    TextEditor(text: field(i, \.transcription)).font(.callout).frame(minHeight: 90)
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(.quaternary))
                        .accessibilityLabel(CaseContextText.text("slice.res.transcription", "Transcription"))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(CaseContextText.text("slice.res.interpretation", "Interpretation (the researcher's, not the source's)")).font(.caption.weight(.semibold))
                    TextEditor(text: field(i, \.interpretation)).font(.callout).frame(minHeight: 90)
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(.quaternary))
                        .accessibilityLabel(CaseContextText.text("slice.res.interpretation", "Interpretation (the researcher's, not the source's)"))
                }
            }
            ForEach(Array(it.uncertain.enumerated()), id: \.offset) { _, u in
                Text(Self.uncertainLine(u))
                    .font(.caption).foregroundStyle(.orange)
            }
            HStack {
                TextField(CaseContextText.text("slice.ui.res.span", "Uncertain passage, as read"), text: Binding(get: { span[it.id] ?? "" }, set: { span[it.id] = $0 }))
                TextField(CaseContextText.text("slice.ui.res.alternatives", "Possible readings (separated by ;)"), text: Binding(get: { alternatives[it.id] ?? "" }, set: { alternatives[it.id] = $0 }))
                TextField(CaseContextText.text("slice.ui.hr.termNote", "Note"), text: Binding(get: { note[it.id] ?? "" }, set: { note[it.id] = $0 })).frame(width: 140)
                Button(CaseContextText.text("slice.ui.add", "Add")) {
                    let alts = (alternatives[it.id] ?? "").split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                    research.items[i].uncertain.append(UncertainReading(span: span[it.id] ?? "", alternatives: alts, note: note[it.id] ?? ""))
                    span[it.id] = nil; alternatives[it.id] = nil; note[it.id] = nil
                }
                .disabled(reason: blank(span[it.id] ?? "") ? CaseContextText.text("slice.ui.res.spanFirst", "Copy the doubtful passage as read.") : nil)
            }
            SliceField(CaseContextText.text("slice.res.citation", "Citation"), text: field(i, \.citation))
            ArchivalLocatorEditor(item: $research.items[i])
        }
    }
}

// MARK: - 8 Genealogist — research log incl. no-result searches; outstanding search from a candidate, event or source

struct GenealogySliceEditor: View {
    @Binding var file: GenealogyProofFile
    let act: SliceActions
    @State private var search = GNSearch()
    @State private var foundNothing = false
    @State private var evKind = ""
    @State private var evPerson = ""
    @State private var evDate = ""
    @State private var evDateNorm = ""
    @State private var evPlace = ""
    @State private var evJurisdiction = ""
    @State private var evPlaceNorm = ""
    @State private var evSource = ""
    @State private var linkKind: OutstandingSearch.LinkKind = .candidate
    @State private var linked = ""
    @State private var plan = ""
    @State private var child = ""
    @State private var candidates = ""
    @State private var conflictEvidence = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SliceField(CaseContextText.text("slice.gen.question", "Research question"), text: $file.question)
            GenealogyProofEditor(file: $file)
            log
            events
            outstanding
            conflicts
        }
    }

    private var log: some View {
        SliceBox(title: CaseContextText.text("slice.gen.log", "Research log")) {
            ForEach($file.log) { $s in
                HStack {
                    Label(GenealogyProofFile.logLine(s), systemImage: s.outcome == .found ? "doc.text.magnifyingglass" : "circle.slash")
                        .font(.caption).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    // Form standards §B8 — the result is a structured code, never read from the words.
                    Picker(CaseContextText.text("gen.ui.outcome", "Result"), selection: $s.outcome) {
                        Text(CaseContextText.text("gen.outcome.unclassified", "result not classified")).tag(GNSearchOutcome?.none)
                        ForEach(GNSearchOutcome.allCases, id: \.self) { Text($0.label).tag(GNSearchOutcome?.some($0)) }
                    }
                    .labelsHidden().frame(width: 170)
                }
            }
            HStack {
                TextField(CaseContextText.text("slice.ui.date", "Date"), text: $search.date).frame(width: 110)
                TextField(CaseContextText.text("slice.ui.res.repository", "Repository"), text: $search.repository)
                TextField(CaseContextText.text("slice.ui.gen.collection", "Collection and years covered"), text: $search.source)
            }
            HStack {
                Toggle(CaseContextText.text("slice.ui.gen.nothing", "Found nothing"), isOn: $foundNothing)
                TextField(foundNothing ? CaseContextText.text("slice.ui.gen.scope", "What the search covered (a negative search needs its scope)")
                                       : CaseContextText.text("slice.ui.gen.result", "What it found, with the record locator"), text: $search.result)
                Button(CaseContextText.text("slice.ui.gen.log", "Log the search")) {
                    var s = search
                    s.outcome = foundNothing ? .negative : .found
                    if foundNothing { s.coverage = clean(s.result) ?? s.source; s.result = "" }
                    file.log.append(s)
                    search = GNSearch(); foundNothing = false
                }
                .disabled(reason: blank(search.repository) || blank(search.source) ? CaseContextText.text("slice.ui.gen.searchFirst", "Name the repository and the collection searched.") : nil)
                .accessibilityIdentifier("slice.gen.logSearch")
            }
        }
    }

    private var events: some View {
        SliceBox(title: CaseContextText.text("slice.gen.events", "Events (as transcribed)")) {
            ForEach(file.events) { e in
                Text(eventLine(e)).font(.caption).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                TextField(CaseContextText.text("slice.ui.gen.kind", "Event"), text: $evKind).frame(width: 120)
                TextField(CaseContextText.text("slice.ui.gen.person", "Person"), text: $evPerson)
                TextField(CaseContextText.text("slice.ui.gen.source", "Source"), text: $evSource)
            }
            HStack {
                TextField(CaseContextText.text("slice.ui.gen.date", "Date as written"), text: $evDate)
                TextField(CaseContextText.text("slice.ui.gen.dateNorm", "Read as (optional)"), text: $evDateNorm).frame(width: 140)
            }
            HStack {
                TextField(CaseContextText.text("slice.ui.gen.place", "Place as written"), text: $evPlace)
                TextField(CaseContextText.text("slice.ui.gen.jurisdiction", "Jurisdiction at the time"), text: $evJurisdiction)
                TextField(CaseContextText.text("slice.ui.gen.placeNorm", "Today (optional)"), text: $evPlaceNorm).frame(width: 140)
            }
            Button(CaseContextText.text("slice.ui.add", "Add")) {
                file.events.append(GenealogyEvent(kind: evKind, person: evPerson,
                                                  date: TranscribedFact(asWritten: evDate, historicalJurisdiction: nil, normalized: clean(evDateNorm)),
                                                  place: TranscribedFact(asWritten: evPlace, historicalJurisdiction: clean(evJurisdiction), normalized: clean(evPlaceNorm)),
                                                  source: evSource))
                evKind = ""; evPerson = ""; evDate = ""; evDateNorm = ""; evPlace = ""; evJurisdiction = ""; evPlaceNorm = ""; evSource = ""
            }
            .disabled(reason: blank(evKind) || blank(evSource) ? CaseContextText.text("slice.ui.gen.eventFirst", "Name the event and its source.") : nil)
        }
    }

    private func eventLine(_ e: GenealogyEvent) -> String {
        var o = "\(e.kind), \(e.person): “\(e.date.asWritten)”"
        if let n = e.date.normalized { o += " [\(n)]" }
        o += ", “\(e.place.asWritten)”"
        if let j = e.place.historicalJurisdiction { o += " (\(j))" }
        if let n = e.place.normalized { o += " [\(n)]" }
        return o + " — \(e.source)"
    }

    private func linkLabel(_ k: OutstandingSearch.LinkKind) -> String {
        switch k {
        case .candidate: return CaseContextText.text("slice.ui.gen.link.candidate", "A candidate")
        case .event: return CaseContextText.text("slice.ui.gen.link.event", "An event")
        case .source: return CaseContextText.text("slice.ui.gen.link.source", "A source")
        }
    }

    private func linkedName(_ o: OutstandingSearch) -> String {
        if o.linkKind == .event, let e = file.events.first(where: { $0.id.uuidString == o.linkedID }) { return "\(e.kind), \(e.person)" }
        return o.linkedID
    }

    /// One outstanding search: the plan, and what it was raised from.
    private func outstandingLine(_ o: OutstandingSearch) -> String {
        let plan = o.plan
        let kind = linkLabel(o.linkKind).lowercased()
        let name = linkedName(o)
        return String(localized: "\(plan) — raised from \(kind) \(name)", bundle: L10n.bundle,
                      comment: "An outstanding search. Arguments: the planned search, the kind of thing it was raised from (e.g. “a candidate”), that thing's name.")
    }

    private var outstanding: some View {
        SliceBox(title: CaseContextText.text("slice.gen.outstanding", "Outstanding searches")) {
            ForEach(Array(file.outstanding.enumerated()), id: \.element.id) { i, o in
                Toggle(isOn: Binding(get: { file.outstanding[i].done }, set: { file.outstanding[i].done = $0 })) {
                    Text(outstandingLine(o))
                        .font(.caption)
                }
                .toggleStyle(.platformCheckbox)
            }
            HStack {
                Picker(CaseContextText.text("slice.ui.gen.raisedFrom", "Raised from"), selection: $linkKind) {
                    ForEach([OutstandingSearch.LinkKind.candidate, .event, .source], id: \.self) { Text(linkLabel($0)).tag($0) }
                }
                .frame(maxWidth: 240)
                .onChange(of: linkKind) { _, _ in linked = "" }
                switch linkKind {
                case .event:
                    Picker(CaseContextText.text("slice.ui.gen.kind", "Event"), selection: $linked) {
                        Text(CaseContextText.text("slice.ui.choose", "Choose…")).tag("")
                        ForEach(file.events) { e in Text(verbatim: "\(e.kind), \(e.person)").tag(e.id.uuidString) }   // l10n-exempt: the record's own event and name
                    }
                    .labelsHidden()
                case .source:
                    Picker(CaseContextText.text("slice.ui.gen.source", "Source"), selection: $linked) {
                        Text(CaseContextText.text("slice.ui.choose", "Choose…")).tag("")
                        ForEach(Array(Set(file.events.map(\.source) + file.log.map(\.source))).sorted(), id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                case .candidate:
                    TextField(CaseContextText.text("slice.ui.gen.candidate", "Candidate person"), text: $linked)
                }
            }
            HStack {
                TextField(CaseContextText.text("slice.ui.gen.plan", "The search to do"), text: $plan)
                Button(CaseContextText.text("slice.ui.add", "Add")) {
                    file.outstanding.append(OutstandingSearch(linkKind: linkKind, linkedID: linked, plan: plan))
                    plan = ""; linked = ""
                }
                .disabled(reason: blank(plan) || blank(linked) ? CaseContextText.text("slice.ui.gen.planFirst", "Say what to search and what raised it.") : nil)
            }
        }
    }

    private var conflicts: some View {
        SliceBox(title: CaseContextText.text("slice.gen.conflicts", "Unresolved parentage conflict")) {
            ForEach(Array(file.conflicts.enumerated()), id: \.element.id) { i, c in
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "\(c.child): " + c.candidates.joined(separator: " / ") + " — \(c.evidence)").font(.callout)   // l10n-exempt: the record's own names and evidence
                        .foregroundStyle(c.isResolved ? Color.primary : Color.orange)
                    TextField(CaseContextText.text("slice.ui.gen.resolution", "Conclusion, once the evidence resolves it"),
                              text: Binding(get: { file.conflicts[i].resolution ?? "" }, set: { file.conflicts[i].resolution = clean($0) }))
                }
            }
            HStack {
                TextField(CaseContextText.text("slice.ui.gen.child", "Child"), text: $child).frame(width: 140)
                TextField(CaseContextText.text("slice.ui.gen.candidates", "Candidate parents (separated by /)"), text: $candidates)
            }
            HStack {
                TextField(CaseContextText.text("slice.ui.gen.conflictEvidence", "The evidence that conflicts"), text: $conflictEvidence)
                Button(CaseContextText.text("slice.ui.add", "Add")) {
                    let names = candidates.split(separator: "/").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                    file.conflicts.append(ParentageConflict(child: child, candidates: names, evidence: conflictEvidence))
                    child = ""; candidates = ""; conflictEvidence = ""
                }
                .disabled(reason: blank(child) || blank(candidates) ? CaseContextText.text("slice.ui.gen.conflictFirst", "Name the child and the candidates.") : nil)
            }
        }
    }
}

// MARK: - 9 Individual / Family — remedy, papers sent, reference, promised reply, waiting, their closure vs my outcome

struct DisputeSliceEditor: View {
    @Binding var record: PersonalDisputeRecord
    let act: SliceActions

    /// The other side's reference, and the date they promised a reply by (if they did).
    static func referenceLine(_ reference: String, promisedBy: String?) -> String {
        guard let promised = promisedBy else {
            return String(localized: "Their reference: \(reference)", bundle: L10n.bundle, comment: "Personal dispute. Argument: the other side's reference.")
        }
        return String(localized: "Their reference: \(reference) · Reply promised by \(promised)", bundle: L10n.bundle,
                      comment: "Personal dispute. Arguments: the other side's reference, the date they promised a reply by.")
    }
    @State private var paper = ""
    @State private var sentOn = ""
    @State private var via = ""
    @State private var reference = ""
    @State private var promised = ""
    @State private var docName = ""
    @State private var member = ""
    @State private var linked = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SliceBox(title: CaseContextText.text("slice.ui.ind.what", "What happened")) {
                SliceField(CaseContextText.text("slice.ui.ind.organisation", "Organisation"), text: $record.counterparty)
                SliceField(CaseContextText.text("slice.ind.asked", "What I asked for"), text: $record.remedyRequested)
            }
            PersonalLetterEditor(record: $record, act: act)
            sent
            replyBox
            outcome
            papers
        }
    }

    private var sent: some View {
        SliceBox(title: CaseContextText.text("slice.ui.ind.sent", "What I sent")) {
            ForEach(record.papersSent) { p in Text(verbatim: "\(p.name) — \(p.sentOn), \(p.via)").font(.caption) }   // l10n-exempt: the person's own entries
            HStack {
                TextField(CaseContextText.text("slice.ui.ind.paper", "What"), text: $paper)
                TextField(CaseContextText.text("slice.ui.date", "Date"), text: $sentOn).frame(width: 120)
                TextField(CaseContextText.text("slice.ui.ind.via", "How (post, email, portal)"), text: $via).frame(width: 170)
                Button(CaseContextText.text("slice.ui.ind.record", "Record what I sent")) {
                    record.papersSent.append(PaperSent(name: paper, sentOn: sentOn, via: via))
                    paper = ""; sentOn = ""; via = ""
                }
                .disabled(reason: blank(paper) ? CaseContextText.text("slice.ui.ind.paperFirst", "Say what you sent.") : nil)
                .accessibilityIdentifier("slice.ind.recordSent")
            }
        }
    }

    private var replyBox: some View {
        SliceBox(title: CaseContextText.text("slice.ui.ind.replies", "Their reference and reply")) {
            if let r = record.externalReference {
                Text(Self.referenceLine(r, promisedBy: record.replyPromisedBy))
                    .font(.callout)
            }
            HStack {
                TextField(CaseContextText.text("slice.ind.reference", "Their reference"), text: $reference)
                TextField(CaseContextText.text("slice.ind.promised", "Reply promised by"), text: $promised).frame(width: 160)
                Button(CaseContextText.text("slice.ui.ind.ack", "They acknowledged it")) {
                    record.acknowledged(reference: reference, replyPromisedBy: clean(promised))
                    reference = ""; promised = ""
                }
                .disabled(reason: blank(reference) ? CaseContextText.text("slice.ui.ind.refFirst", "Type the reference they gave.") : nil)
            }
            Picker(CaseContextText.text("slice.ind.theirStatus", "Their status"), selection: $record.externalState) {
                ForEach([DisputeExternalState.notSent, .waitingForReply, .replied, .closedByThem], id: \.self) { Text($0.label).tag($0) }
            }
            .frame(maxWidth: 380)
        }
    }

    private var outcome: some View {
        SliceBox(title: CaseContextText.text("slice.ind.myOutcome", "What actually happened for me")) {
            Picker(CaseContextText.text("slice.ind.myOutcome", "What actually happened for me"), selection: $record.personalOutcome) {
                ForEach([DisputePersonalOutcome.pending, .remedyReceived, .partlyReceived, .notReceived], id: \.self) { Text($0.label).tag($0) }
            }
            .labelsHidden().frame(maxWidth: 380)
            TextField(CaseContextText.text("slice.ui.ind.actual", "In your words (for example: the refund arrived on 3 May)"),
                      text: Binding(get: { record.actualResult ?? "" }, set: { record.actualResult = clean($0) }))
            Text(CaseContextText.text("slice.ui.ind.closeNote", "Their closing it does not finish it for you: only what you actually received, or another outcome you accept, does."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var papers: some View {
        SliceBox(title: CaseContextText.text("slice.ui.ind.papers", "My papers")) {
            ForEach(Array(record.documents.enumerated()), id: \.element.id) { i, d in
                Toggle(isOn: Binding(get: { record.documents[i].linkedToDispute }, set: { v in
                    var n = HouseholdDocument(name: d.name, member: d.member, linkedToDispute: v); n.id = d.id
                    record.documents[i] = n
                })) {
                    Text(verbatim: "\(d.name) — \(d.member)").font(.caption)   // l10n-exempt: the person's own entries
                }
                .toggleStyle(.platformCheckbox)
            }
            Text(CaseContextText.text("slice.ui.ind.packetNote", "Only the ticked papers go into a packet you share; the household's other records stay out."))
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                TextField(CaseContextText.text("slice.ui.ind.docName", "Paper"), text: $docName)
                TextField(CaseContextText.text("slice.ui.ind.member", "Whose"), text: $member).frame(width: 120)
                Toggle(CaseContextText.text("slice.ui.ind.inPacket", "In this packet"), isOn: $linked)
                Button(CaseContextText.text("slice.ui.add", "Add")) {
                    record.documents.append(HouseholdDocument(name: docName, member: member, linkedToDispute: linked))
                    docName = ""; member = ""; linked = true
                }
                .disabled(reason: blank(docName) ? CaseContextText.text("slice.ui.ind.docFirst", "Name the paper.") : nil)
            }
        }
    }
}
