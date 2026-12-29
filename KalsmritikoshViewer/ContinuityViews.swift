//
//  ContinuityViews.swift
//  KalsmritikoshViewer
//
//  iOS completion instructions 2026-12-13 §7 S7 — "Devices and copies" inside a case. No Mac or sync service is needed: a
//  case goes as a package by any route the person chooses (Files, AirDrop, a disk). The screen shows what is pending for
//  each device and the last delivery a receipt confirmed; packages still without a receipt and refused ones (with why);
//  decisions made differently on two devices, side by side, until a person chooses; the person's own devices apart from
//  colleagues'; and plainly what taking a device or a role away cannot do (recall copies already made). Backups for a
//  replacement device, the recovery kit and the key change are in the same place.
//

#if os(iOS) && !KALS_APP_TESTS   // the Viewer's screens; not built into the app's test bundle
import SwiftUI
import UniformTypeIdentifiers

enum ContinuityWords {
    static func refusal(_ raw: String?) -> String {
        switch CaseTransferRefusal(rawValue: raw ?? "") {
        case .notAPackage?: return ViewerText.text("transfer.refusal.notAPackage", "This is not a case package.")
        case .newerVersion?, .unknownColumns?: return ViewerText.text("transfer.refusal.newer", "It was made by a newer version of the app. Update this device, then open it again.")
        case .badSignature?: return ViewerText.text("transfer.refusal.signature", "It is not signed by the device it names. It may have been changed.")
        case .wrongPassphrase?: return ViewerText.text("transfer.refusal.passphrase", "The passphrase does not open it.")
        case .damaged?, .storeFailed?: return ViewerText.text("transfer.refusal.damaged", "It is damaged or could not be stored.")
        case .objectMissing?: return ViewerText.text("transfer.refusal.missing", "An original is missing from it.")
        case .objectChanged?: return ViewerText.text("transfer.refusal.changed", "An original in it does not match its recorded digest.")
        case .revokedDevice?: return ViewerText.text("transfer.refusal.revoked", "It comes from a device taken off the list (lost or replaced).")
        case .deviceKeyChanged?: return ViewerText.text("transfer.refusal.key", "The sending device's key has changed since it was first seen.")
        case .notForYou?: return ViewerText.text("transfer.refusal.notForYou", "It was made for someone else.")
        case .notInCase?: return ViewerText.text("transfer.refusal.notInCase", "You have no role in a case it carries.")
        case .deviceLocked?: return ViewerText.text("transfer.refusal.locked", "Nothing was imported: this device is locked, so the originals could not be stored safely. Unlock it and open the package again.")
        case nil: return raw ?? ""
        }
    }

    static func table(_ t: String) -> String {
        switch t {
        case "finding_revisions": return ViewerText.text("transfer.kind.findingRevision", "Finding wording")
        case "finding_decisions": return ViewerText.text("transfer.kind.findingDecision", "Finding decision")
        case "case_revisions": return ViewerText.text("transfer.kind.caseContext", "Case context")
        case "work_products": return ViewerText.text("transfer.kind.workProduct", "Work product")
        case "case_stages": return ViewerText.text("transfer.kind.stage", "Closed or reopened")
        case "custody_holders": return ViewerText.text("transfer.kind.holder", "Who holds an item")
        case "identity_decisions": return ViewerText.text("transfer.kind.identity", "Same person or not")
        case "report_issues": return ViewerText.text("transfer.kind.report", "Report version")
        default: return ViewerText.text("transfer.kind.other", "Another decision")
        }
    }
}

struct CaseContinuityView: View {
    let workspace: CaseWorkspace
    let caseID: UUID
    @State private var status: CaseContinuity?
    @State private var members: [CaseMember] = []
    @State private var deviceName = ""
    @State private var passphrase = ""
    @State private var colleague = ""
    /// Restricted items this person may open, and those chosen to go into a colleague's copy on purpose.
    @State private var restricted: [CaseRestrictedItem] = []
    @State private var including: Set<UUID> = []
    @State private var notes: [String: String] = [:]
    @State private var revoking: CasePeerState?
    @State private var revokeReason = ""
    @State private var picking: Picking?
    @State private var made: URL?
    @State private var receiptToSend: URL?
    @State private var message: String?
    @State private var kitOutdated = false
    @State private var confirmRotate = false
    private enum Picking { case package, receipt }

    var body: some View {
        List {
            if let message { Section { Text(message) } }
            if let s = status { overview(s) }
            sendSection
            receiveSection
            if let s = status { conflictSection(s); deviceSection(s, kind: .own); deviceSection(s, kind: .colleague); historySection(s) }
            keysSection
        }
        .navigationTitle(ViewerText.text("transfer.title", "Devices and copies"))
        .task { await load() }
        .refreshable { await load() }
        .fileImporter(isPresented: Binding(get: { picking != nil }, set: { if !$0 { picking = nil } }),
                      allowedContentTypes: picking == .receipt ? [.item] : [.folder]) { r in
            guard case .success(let url) = r else { return }
            let which = picking
            Task {
                if which == .receipt { await acceptReceipt(url) } else { await receive(url) }
            }
        }
        .alert(ViewerText.text("transfer.revoke.title", "Take this device off the list?"), isPresented: Binding(get: { revoking != nil }, set: { if !$0 { revoking = nil } })) {
            TextField(ViewerText.text("transfer.revoke.reason", "Why (lost, stolen, replaced)"), text: $revokeReason)
            Button(ViewerText.text("transfer.revoke.confirm", "Take it off"), role: .destructive) { Task { await revoke() } }
            Button(ViewerText.text("common.cancel", "Cancel"), role: .cancel) { revoking = nil }
        } message: {
            Text(ViewerText.text("transfer.revoke.limits", "From now on anything it sends is refused here, and on your other devices once they receive a package from this one. It cannot erase the copies already on that device: they stay protected only by that device's own lock."))
        }
        .confirmationDialog(ViewerText.text("transfer.rotate.title", "Change the key for all cases on this device?"), isPresented: $confirmRotate) {
            Button(ViewerText.text("transfer.rotate.confirm", "Change the key")) { Task { await rotate() } }
        } message: {
            Text(ViewerText.text("transfer.rotate.explain", "Every case and original is encrypted again with a new key. Your current recovery kit stops working; make a new one straight after."))
        }
    }

    // MARK: Sections

    @ViewBuilder private func overview(_ s: CaseContinuity) -> some View {
        Section {
            if s.onlyOnThisDevice {
                Label(ViewerText.text("transfer.onlyHere", "This case is only on this device. Send it to another of your devices or make a backup."), systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
            if !s.openConflicts.isEmpty {
                Label(ViewerText.format("transfer.conflicts.count", "%1$@ decision(s) were made differently on two devices. Nothing is issued until you choose.", String(s.openConflicts.count)),
                      systemImage: "arrow.triangle.branch").foregroundStyle(.orange)
            }
            if s.heldForRole > 0 {
                Text(ViewerText.format("transfer.heldForRole", "%1$@ change(s) came from someone whose role did not allow them at that time. They are kept and shown, never applied.", String(s.heldForRole)))
                    .font(.callout)
            }
            Text(ViewerText.format("transfer.thisDevice", "This device: %1$@ · fingerprint %2$@", s.device.name, s.fingerprint)).font(.caption)
        }
    }

    private var sendSection: some View {
        Section {
            SecureField(ViewerText.text("transfer.passphrase", "Passphrase for this package"), text: $passphrase)
            Button { Task { await send(.ownDevice) } } label: {
                Label(ViewerText.text("transfer.sendOwn", "Send to my other device"), systemImage: "ipad.and.iphone")
            }.disabled(passphrase.isEmpty)
            Picker(ViewerText.text("transfer.colleague", "Colleague"), selection: $colleague) {
                Text(ViewerText.text("transfer.colleague.none", "Choose")).tag("")
                ForEach(members.filter { $0.name != workspace.actor.name && $0.role.operations.contains(.read) }, id: \.self) { m in
                    Text(verbatim: "\(m.name) · \(CaseWords.role(m.role))").tag(m.name)
                }
            }
            if !restricted.isEmpty {
                Text(ViewerText.text("transfer.restricted.note", "Restricted papers (health papers, sensitive family papers, a restricted record's items, a protected source's material) are left out of a colleague's copy and listed as left out. Include one only on purpose, for a colleague allowed to see it."))
                    .font(.caption)
                ForEach(restricted) { item in
                    Toggle(isOn: Binding(get: { including.contains(item.id) }, set: { on in if on { including.insert(item.id) } else { including.remove(item.id) } })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ViewerText.format("transfer.restricted.include", "Include “%1$@” on purpose", item.title))
                            if !item.allowed.isEmpty {
                                Text(ViewerText.format("transfer.restricted.allowed", "Only for: %1$@", item.allowed.joined(separator: ", "))).font(.caption)
                            }
                        }
                    }
                }
            }
            Button { Task { await send(.colleague) } } label: {
                Label(ViewerText.text("transfer.sendColleague", "Share with this colleague"), systemImage: "person.2")
            }.disabled(passphrase.isEmpty || colleague.isEmpty)
            if let made {
                ShareLink(item: made) { Label(ViewerText.text("transfer.shareMade", "Send the package…"), systemImage: "square.and.arrow.up") }
            }
        } header: {
            Text(ViewerText.text("transfer.send", "Send"))
        } footer: {
            Text(ViewerText.text("transfer.send.footer", "No Mac or sync service is needed: send the package by any route you trust and tell the passphrase another way. It is never kept. A change counts as delivered only when the other device's receipt comes back."))
        }
    }

    private var receiveSection: some View {
        Section(ViewerText.text("transfer.receive", "Receive")) {
            Button { picking = .package } label: { Label(ViewerText.text("transfer.openPackage", "Open a package…"), systemImage: "tray.and.arrow.down") }
                .disabled(passphrase.isEmpty)
            Button { picking = .receipt } label: { Label(ViewerText.text("transfer.openReceipt", "Open a receipt…"), systemImage: "checkmark.message") }
            if let receiptToSend {
                ShareLink(item: receiptToSend) { Label(ViewerText.text("transfer.sendReceipt", "Send the receipt back…"), systemImage: "square.and.arrow.up") }
            }
        }
    }

    @ViewBuilder private func conflictSection(_ s: CaseContinuity) -> some View {
        if !s.conflicts.isEmpty {
            Section(ViewerText.text("transfer.conflicts", "Decisions made on two devices")) {
                ForEach(s.conflicts) { c in conflictRow(c) }
            }
        }
    }

    @ViewBuilder private func conflictRow(_ c: CaseSyncConflict) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(ContinuityWords.table(c.table)).font(.headline)
            ForEach(c.sides) { side in
                VStack(alignment: .leading, spacing: 2) {
                    Text(side.origin == .local ? ViewerText.text("transfer.side.here", "On this device") : ViewerText.text("transfer.side.there", "From the other device"))
                        .font(.caption.weight(.semibold))
                    Text(verbatim: side.value).font(.callout)
                    Text(verbatim: "\(side.actor) · \(side.at?.formatted(date: .abbreviated, time: .shortened) ?? "")").font(.caption).foregroundStyle(.secondary)
                    if side.held { Text(ViewerText.text("transfer.side.held", "Kept aside, not in force")).font(.caption).foregroundStyle(.orange) }
                    if c.isOpen {
                        Button(ViewerText.text("transfer.keepThis", "This one stands")) { Task { await resolve(c, side) } }
                            .disabled((notes[c.key] ?? "").trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
            if c.isOpen {
                TextField(ViewerText.text("transfer.note", "Why (required)"), text: Binding(get: { notes[c.key] ?? "" }, set: { notes[c.key] = $0 }))
            } else {
                Text(ViewerText.format("transfer.resolved", "Chosen by %1$@: %2$@", c.resolvedBy ?? "", c.note ?? "")).font(.caption)
            }
        }
    }

    @ViewBuilder private func deviceSection(_ s: CaseContinuity, kind: CasePeerState.Kind) -> some View {
        let peers = s.peers.filter { $0.kind == kind }
        if !peers.isEmpty {
            Section {
                ForEach(peers) { p in peerRow(p) }
            } header: {
                Text(kind == .own ? ViewerText.text("transfer.own", "Your devices") : ViewerText.text("transfer.colleagues", "Colleagues' devices"))
            } footer: {
                Text(kind == .own
                     ? ViewerText.text("transfer.own.footer", "Taking a device off the list refuses what it sends from now on. It cannot erase what is already on it.")
                     : ViewerText.text("transfer.colleagues.footer", "A colleague's copy follows the role they hold. Taking their role away stops their later changes counting here; it does not recall copies they already have or anything already exported."))
            }
        }
    }

    @ViewBuilder private func peerRow(_ p: CasePeerState) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: p.kind == .own ? p.name : "\(p.person) · \(p.name)").font(.headline)
            Text(ViewerText.format("transfer.fingerprint", "Fingerprint %1$@", p.fingerprint)).font(.caption).foregroundStyle(.secondary)
            if let r = p.revokedAt {
                Text(ViewerText.format("transfer.revoked", "Taken off the list %1$@: %2$@", r.formatted(date: .abbreviated, time: .omitted), p.revokedReason ?? ""))
                    .font(.caption).foregroundStyle(.red)
            } else {
                Text(p.lastConfirmed.map { ViewerText.format("transfer.confirmed", "Last confirmed delivery: %1$@", $0.formatted(date: .abbreviated, time: .shortened)) }
                     ?? ViewerText.text("transfer.neverConfirmed", "No delivery confirmed yet")).font(.caption)
                if let n = p.pending {
                    Text(n == 0 ? ViewerText.text("transfer.upToDate", "It holds everything in this case.")
                                : ViewerText.format("transfer.pending", "%1$@ change(s) here are not yet confirmed there.", String(n))).font(.caption)
                }
                if p.kind == .own {
                    Button(ViewerText.text("transfer.revoke", "Lost or replaced…"), role: .destructive) { revokeReason = ""; revoking = p }.font(.caption)
                }
            }
        }
    }

    @ViewBuilder private func historySection(_ s: CaseContinuity) -> some View {
        let waiting = s.awaitingReceipt
        let refused = s.transfers.filter { $0.receiptOutcome == "refused" || ($0.direction == "received" && $0.status == "refused") }
        if !waiting.isEmpty || !refused.isEmpty {
            Section(ViewerText.text("transfer.history", "Packages")) {
                ForEach(waiting) { t in
                    Text(ViewerText.format("transfer.waiting", "Sent %1$@ to %2$@ — no receipt yet", t.at.formatted(date: .abbreviated, time: .shortened), t.person)).font(.callout)
                }
                ForEach(refused) { t in
                    VStack(alignment: .leading) {
                        Text(t.direction == "sent" ? ViewerText.format("transfer.refusedThere", "Refused by the other device (%1$@)", t.at.formatted(date: .abbreviated, time: .shortened))
                                                   : ViewerText.format("transfer.refusedHere", "Refused here (%1$@)", t.at.formatted(date: .abbreviated, time: .shortened)))
                            .foregroundStyle(.orange)
                        Text(ContinuityWords.refusal(t.receiptReason ?? String(t.detail.split(separator: ":").first ?? ""))).font(.caption)
                    }
                }
            }
        }
    }

    private var keysSection: some View {
        Section {
            HStack {
                TextField(ViewerText.text("transfer.deviceName", "This device's name"), text: $deviceName)
                Button(ViewerText.text("transfer.saveName", "Save")) { Task { await saveName() } }.disabled(deviceName.isEmpty)
            }
            Button { Task { await backup() } } label: {
                Label(ViewerText.text("transfer.backup", "Back up every case"), systemImage: "externaldrive")
            }.disabled(passphrase.isEmpty)
            Button { Task { await makeKit() } } label: {
                Label(ViewerText.text("transfer.kit", "Make a recovery kit"), systemImage: "key")
            }.disabled(passphrase.isEmpty)
            if kitOutdated {
                Text(ViewerText.text("transfer.kitOutdated", "Your recovery kit is from before the last key change and no longer opens your cases. Make a new one.")).foregroundStyle(.orange)
            }
            Button(ViewerText.text("transfer.rotate", "Change the key…")) { confirmRotate = true }
        } header: {
            Text(ViewerText.text("transfer.keys", "Backup, recovery and keys"))
        } footer: {
            Text(ViewerText.text("transfer.keys.footer", "A backup holds every case you have a role in (not the inbox), for a replacement device: open it there with the same passphrase. The recovery kit opens this device's cases if its key is lost; keep it apart from the device."))
        }
    }

    // MARK: Actions

    private func load() async {
        let s = workspace.store, a = workspace.actor
        switch await s.continuity(of: caseID, as: a) {
        case .available(let c): status = c; if deviceName.isEmpty { deviceName = c.device.name }
        case .unavailable(let u): message = CaseWords.reason(u.reason)
        }
        members = await s.members(of: caseID, as: a).value ?? []
        restricted = await s.restrictedItems(in: caseID, as: a).value ?? []
        kitOutdated = await s.recoveryKitOutdated()
    }

    private func outbox(_ name: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("outbox-" + UUID().uuidString, isDirectory: true).appendingPathComponent(name)
    }

    private func send(_ purpose: CaseTransferPurpose) async {
        let folder = outbox("case-\(caseID.uuidString.prefix(8)).\(CaseTransferFormat.packageExtension)")
        try? FileManager.default.createDirectory(at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
        let who: String? = purpose == .colleague ? colleague : nil
        let chosen = purpose == .colleague ? including : []
        switch await workspace.store.sendCase(caseID, purpose: purpose, colleague: who, including: chosen, passphrase: passphrase, to: folder, as: workspace.actor) {
        case .available(let sent):
            made = sent.folder
            message = ViewerText.format("transfer.made", "Package ready: %1$@ change(s), %2$@ original(s).", String(sent.events), String(sent.objects))
            if !sent.omitted.isEmpty {
                let items = sent.omitted.filter { $0.kind == .evidence }.count
                message = (message ?? "") + " " + ViewerText.format("transfer.omitted", "Left out of the colleague's copy: %1$@ restricted item(s), %2$@ restricted record(s).",
                                                                    String(items), String(sent.omitted.count - items))
            }
        case .unavailable(let u): message = CaseWords.reason(u.reason)
        }
        await load()
    }

    private func receive(_ url: URL) async {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        switch await workspace.store.receive(url, passphrase: passphrase, as: workspace.actor) {
        case .available(let r):
            if let refusal = r.refusal {
                message = ViewerText.text("transfer.refusedNothing", "Nothing was applied.") + " " + ContinuityWords.refusal(refusal.rawValue)
            } else {
                message = ViewerText.format("transfer.applied", "Applied %1$@ change(s); %2$@ already here; %3$@ kept aside; %4$@ new decision(s) to choose between.",
                                            String(r.applied), String(r.duplicates), String(r.held + r.refused), String(r.conflicts))
            }
            if let receipt = r.receipt {
                let file = outbox("receipt-\(receipt.packageID.uuidString.prefix(8)).\(CaseTransferFormat.receiptExtension)")
                try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                if (try? CaseTransferPackage.writeReceipt(receipt, to: file)) != nil { receiptToSend = file }
            }
            await workspace.refresh()
        case .unavailable(let u): message = CaseWords.reason(u.reason)
        }
        await load()
    }

    private func acceptReceipt(_ url: URL) async {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        switch await workspace.store.acceptReceipt(url) {
        case .available(let r):
            message = r.outcome == .applied ? ViewerText.text("transfer.receiptApplied", "Delivery confirmed by the other device.")
                                            : ViewerText.text("transfer.receiptRefused", "The other device refused the package.") + " " + ContinuityWords.refusal(r.reason)
        case .unavailable(let u): message = CaseWords.reason(u.reason)
        }
        await load()
    }

    private func resolve(_ c: CaseSyncConflict, _ side: CaseSyncSide) async {
        if let u = await workspace.store.resolveSyncConflict(c.key, in: caseID, keep: side.op, note: notes[c.key] ?? "", as: workspace.actor).unavailable {
            message = CaseWords.reason(u.reason)
        }
        await load()
    }

    private func revoke() async {
        guard let p = revoking else { return }
        if let u = await workspace.store.revokeDevice(p.deviceID, reason: revokeReason, as: workspace.actor).unavailable { message = CaseWords.reason(u.reason) }
        revoking = nil
        await load()
    }

    private func saveName() async {
        if let u = await workspace.store.setDeviceName(deviceName).unavailable { message = CaseWords.reason(u.reason) }
        await load()
    }

    private func backup() async {
        let folder = outbox("cases-backup.\(CaseTransferFormat.packageExtension)")
        try? FileManager.default.createDirectory(at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
        switch await workspace.store.backup(passphrase: passphrase, to: folder, as: workspace.actor) {
        case .available(let b): made = b.folder; message = ViewerText.format("transfer.backupMade", "Backup ready: %1$@ case(s).", String(b.cases.count))
        case .unavailable(let u): message = CaseWords.reason(u.reason)
        }
    }

    private func makeKit() async {
        do {
            let kit = try await workspace.store.recoveryKit(passphrase: passphrase)
            let file = outbox("recovery-kit.json")
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(kit).write(to: file, options: .atomic)
            made = file
            message = ViewerText.text("transfer.kitMade", "Recovery kit ready. Keep it apart from this device.")
        } catch { message = CaseWords.reason(.keyMissing) }
        await load()
    }

    private func rotate() async {
        if let u = await workspace.store.rotateKey().unavailable { message = CaseWords.reason(u.reason) }
        else { message = ViewerText.text("transfer.rotated", "The key was changed. Make a new recovery kit now.") }
        await load()
    }
}
#endif
