//
//  AppState+AutoFill.swift
//  Kalsmritikosh
//
//  Owner 2026-12-06: "with the help of ai let user have a button to auto flow data … everything after ingestions or an update
//  by user it should auto flow to the specific, no manual labour". "Auto-fill this case" does in one press what the case's
//  screens offer one click at a time:
//    1. the AI reads the case (the case picture; once-per-case permission, asked here if not yet given);
//    2. the events the AI found go into the chronology (each quote verified against its document, as for any passage);
//       without an AI reading, the dates the app's rules found go in instead;
//    3. the people the AI found go into People (role "Other"; the AI's role words attached by the existing role step —
//       auto-fill never names anyone a subject);
//    4. a bank statement already in the case is imported whole under the account it names (work that follows money);
//       the amounts found (AI and rules) in the other documents go into Money, unclassified, then the AI's money kinds;
//  Every record added is logged (v225) and shown "Auto-filled · quote checked · not reviewed" until a person accepts it;
//  "Undo this auto-fill" withdraws exactly what one run added, through each record's own retract/withdraw. Findings,
//  dispositions, request fulfilment, approvals and privileged material are never touched.
//

import Foundation
import os

/// What one auto-fill run did, in words for the case's notice.
public nonisolated struct CaseAutoFillReceipt: Sendable, Equatable {
    public var runID: UUID?
    public var chronology = 0
    public var people = 0
    public var money = 0
    public var classified = 0
    public var roles = 0
    public var exhibits = 0
    public var tasks = 0
    public var conflicts = 0
    public var privilegeChecks = 0
    public var issueLinks = 0
    public var statements = 0
    public var skipped: [String] = []
    public var aiNote: String?

    public var added: Int { chronology + people + money + exhibits + tasks }

    public var summary: String {
        // CS3c: each count is a complete phrase with plural forms in the interface language; the list is joined by the
        // locale's own list format.
        let b = L10n.bundle
        var parts: [String] = []
        if chronology > 0 { parts.append(String(localized: "\(chronology) chronology entries", bundle: b)) }
        if people > 0 { parts.append(String(localized: "\(people) people", bundle: b)) }
        if money > 0 { parts.append(String(localized: "\(money) money records", bundle: b)) }
        if exhibits > 0 { parts.append(String(localized: "\(exhibits) exhibits", bundle: b)) }
        if tasks > 0 { parts.append(String(localized: "\(tasks) tasks", bundle: b)) }
        var s: String
        if parts.isEmpty {
            s = String(localized: "Auto-fill found nothing new to add.", bundle: b)
        } else {
            let list = parts.formatted(.list(type: .and).locale(L10n.locale))
            s = String(localized: "Auto-filled \(list) — each marked “not reviewed” until you accept it.", bundle: b)
        }
        if privilegeChecks > 0 { s += " " + String(localized: "\(privilegeChecks) documents read like privileged material: a review task each, nothing marked or sent.", bundle: b) }
        if statements > 0 { s += " " + String(localized: "\(statements) bank statements in the case imported whole, under the account each names, tied to its document.", bundle: b) }
        if issueLinks > 0 { s += " " + String(localized: "\(issueLinks) passages linked to your issues (supporting or contrary), not reviewed.", bundle: b) }
        if conflicts > 0 { s += " " + String(localized: "\(conflicts) possible contradictions wait for your decision in Contradictions.", bundle: b) }
        if classified > 0 { s += " " + String(localized: "\(classified) amounts given a kind by the AI.", bundle: b) }
        if money > 0 {
            s += " " + String(localized: "Amounts found outside bank statements stay out of the money figures until you accept them.", bundle: b,
                              comment: "Auto-fill notice: auto-filled money records are listed but not counted until reviewed")
        }
        if roles > 0 { s += " " + String(localized: "\(roles) roles from the documents added to people.", bundle: b) }
        if let aiNote { s += " " + aiNote }
        if !skipped.isEmpty {
            var list = skipped.prefix(3).joined(separator: "; ")
            if skipped.count > 3 { list += " …" }
            s += " " + String(localized: "Not added: \(list).", bundle: b)
        }
        return s
    }
}

extension AppState {
    /// The most of each kind one run adds (a long case adds the rest on the next run).
    nonisolated static let autoFillLimit = 200

    /// The per-case switch "Auto-fill after every new document" (off by default: each AI run uses credits).
    nonisolated static let autoFillOnNewDocumentsKey = "kalsmritikosh.autofill.onNewDocuments"

    nonisolated static func autoFillsOnNewDocuments(caseID: UUID, defaults: UserDefaults = .standard) -> Bool {
        (defaults.stringArray(forKey: autoFillOnNewDocumentsKey) ?? []).contains(caseID.uuidString)
    }

    nonisolated static func setAutoFillOnNewDocuments(_ on: Bool, caseID: UUID, defaults: UserDefaults = .standard) {
        var ids = Set(defaults.stringArray(forKey: autoFillOnNewDocumentsKey) ?? [])
        if on { ids.insert(caseID.uuidString) } else { ids.remove(caseID.uuidString) }
        defaults.set(ids.sorted(), forKey: autoFillOnNewDocumentsKey)
    }

    /// D4 — whether Auto-fill asks the AI to link passages to this issue: written by the person (not a template's unfilled
    /// prompt) and still undecided.
    nonisolated static func autoFillLinksIssue(_ a: CaseAllegation) -> Bool {
        a.disposition == .pending && !CaseTemplate.isUnfilledPrompt(a.text)
    }

    /// D3 — the numeric date order a case document's own dates establish (nil: none, or both orders appear).
    func documentNumericOrder(caseID: UUID, objectID: UUID, files: CaseFileService) async -> CaseQuoteDate.NumericOrder? {
        do {
            guard let version = try await files.file.sourceVersionToCite(objectID: objectID, caseID: caseID) else { return nil }
            return CaseQuoteDate.numericOrder(evidence: try await files.file.moneyDocumentText(caseID: caseID, document: version))
        } catch {
            KalsmritikoshLog.app.error("Auto-fill: a document's date order was not read: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    /// Run "Auto-fill this case". `trigger` is "button" or "newDocuments".
    func autoFillCase(caseID: UUID, actor: String, trigger: String = "button") async -> Result<CaseAutoFillReceipt, CaseDocumentsAddFailure> {
        guard let db = database, let files = caseFiles else { return .failure(.init(reason: "The ledger isn't ready yet; nothing was added.")) }
        guard PurchaseCenter.shared.allowPaidAction("auto-fill the case") else {
            return .failure(.init(reason: PaidUse.refusal("auto-fill the case")?.reason ?? "Auto-fill needs a subscription."))
        }
        let repo = CaseAutoFillRepository(database: db)
        let who = actor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? InvestigatorProfile.name : actor
        let activity = beginProcess("Auto-filling the case…", total: 4)
        defer { finishProcess(activity) }
        var receipt = CaseAutoFillReceipt()
        let runID: UUID
        do { runID = try await repo.startRun(caseID: caseID, trigger: trigger, actor: who) } catch {
            KalsmritikoshLog.app.error("Auto-fill not started: \(String(describing: error), privacy: .public)")
            return .failure(.init(reason: "Auto-fill could not start: \(error.localizedDescription)"))
        }
        receipt.runID = runID
        func log(_ kind: CaseAutoFillKind, _ id: UUID, _ label: String) async {
            do { try await repo.recordItem(runID: runID, caseID: caseID, kind: kind, recordID: id, label: label) } catch {
                KalsmritikoshLog.app.error("Auto-fill item not logged: \(String(describing: error), privacy: .public)")
            }
        }

        // 1. The AI reads the case (only under the case's permission).
        if let answers = investigationAnswers, OneAI.isSetUp {
            switch await answers.readCasePicture(caseID: caseID) {
            case .read: break
            case .noAI(let why): receipt.aiNote = String(localized: "No new AI reading this time (\(why)): only what the AI found earlier, if anything, was used. Without an AI reading the app finds little by itself.", bundle: L10n.bundle)
            }
        } else {
            receipt.aiNote = String(localized: "AI is not set up, so only what an earlier AI reading found, if anything, was used. Without AI the app finds little by itself; set up AI in Settings ▸ Online.", bundle: L10n.bundle)
        }
        updateProcess(activity, done: 1)
        let records = await caseAIRecords(caseID: caseID)

        // 2. Chronology: the AI's events; without them, the dates the rules found.
        do {
            let journal = try await files.file.journal(caseID: caseID, kind: .chronology)
            var added = Set(journal.compactMap { $0.quote?.trimmingCharacters(in: .whitespacesAndNewlines) })
            let events = CaseAIUnderstanding.timeline(records).filter { e in
                guard e.document != nil, let q = e.quote?.trimmingCharacters(in: .whitespacesAndNewlines), !q.isEmpty else { return false }
                return !added.contains(q)
            }
            if !events.isEmpty {
                // D3 (nine-persona run 2026-12-19): each entry carries the date its quote states — numeric dates in the order
                // the quote, its document or the case's country establishes; never one the quote does not state.
                let country = (try? await CaseContextService(database: db).resolve(caseID: caseID))?.context?.country
                var documentOrder: [UUID: CaseQuoteDate.NumericOrder?] = [:]
                for e in events.prefix(Self.autoFillLimit) {
                    guard let quote = e.quote, let object = e.document else { continue }
                    if documentOrder[object] == nil {
                        documentOrder[object] = .some(await documentNumericOrder(caseID: caseID, objectID: object, files: files))
                    }
                    let order = (documentOrder[object] ?? nil) ?? CaseQuoteDate.numericOrder(country: country)
                    let stated = CaseQuoteDate.stated(quote: quote, hint: e.dateText, order: order)
                    do {
                        let r = try await PassageChronology.add(caseID: caseID, objectID: object, quote: quote, text: e.text,
                                                                eventDate: stated?.date, datePrecision: stated?.precision,
                                                                dateText: e.dateText, dateQualifier: stated?.qualifier,
                                                                timeZoneID: stated?.timeZoneID, caseFiles: files, actor: who)
                        added.insert(quote.trimmingCharacters(in: .whitespacesAndNewlines))
                        receipt.chronology += 1
                        await log(.chronology, r.entryID, e.text)
                    } catch PassageChronologyError.alreadyInChronology {
                        continue
                    } catch {
                        receipt.skipped.append("an event (\(error.localizedDescription))")
                    }
                }
            } else if let record = try await InvestigationCaseRepository(database: db).fetch(caseID: caseID),
                      let facts = await studioCaseFacts(StudioCaseChoice(id: caseID, workspaceID: record.caseHeader.workspaceID, title: record.caseHeader.title),
                                                        includePrivileged: false) {
                for e in CaseChronologyTab.documentDates(facts.events, alreadyAdded: added).prefix(Self.autoFillLimit) {
                    guard let ref = e.refs.first, let quote = ref.quote, !quote.isEmpty else { continue }
                    do {
                        let r = try await PassageChronology.add(caseID: caseID, objectID: ref.objectID, sourceVersionID: ref.sourceVersionID,
                                                                quote: quote, text: e.title, eventDate: e.date, datePrecision: e.precision,
                                                                timeZoneID: e.timeZoneID, caseFiles: files, actor: who)
                        receipt.chronology += 1
                        await log(.chronology, r.entryID, e.title)
                    } catch PassageChronologyError.alreadyInChronology {
                        continue
                    } catch {
                        receipt.skipped.append("a date (\(error.localizedDescription))")
                    }
                }
            }
        } catch {
            KalsmritikoshLog.app.error("Auto-fill chronology step failed: \(String(describing: error), privacy: .public)")
            receipt.skipped.append("the chronology (\(error.localizedDescription))")
        }
        updateProcess(activity, done: 2)

        // 3. People the AI found (role "Other"; the AI's own role words become roles below).
        do {
            let have = Set(try await files.file.people(caseID: caseID).map { $0.name.lowercased() })
            let tool = CaseDeconfliction(database: db)
            let ctx = try? await tool.prepare(caseID: caseID)
            for p in CaseAIUnderstanding.people(records).filter({ !have.contains($0.name.lowercased()) }).prefix(Self.autoFillLimit) {
                let notes = CaseAutoFillMark.pending + (p.roles.isEmpty ? "." : ": " + p.roles.joined(separator: "; "))
                let entity: UUID?
                if let ctx { entity = try? await tool.autoLinkEntity(ctx, name: p.name, contact: nil) } else { entity = nil }
                do {
                    let id = try await files.file.addPerson(caseID: caseID, name: p.name, role: .other, entityID: entity, contact: nil, notes: notes, actor: who)
                    receipt.people += 1
                    await log(.person, id, p.name)
                } catch {
                    receipt.skipped.append("\(p.name) (\(error.localizedDescription))")
                }
            }
        } catch {
            KalsmritikoshLog.app.error("Auto-fill people step failed: \(String(describing: error), privacy: .public)")
            receipt.skipped.append("people (\(error.localizedDescription))")
        }
        receipt.roles = await applyAIPeopleRoles(caseID: caseID)
        updateProcess(activity, done: 3)

        // 4a. Bank statements already in the case (persona walk 2026-12-07, the forensic accountant): a case document that
        // reads as a statement whole is imported under the account number and currency it states, tied to the document.
        // Nothing is guessed: a statement that names no account or currency, or that the import refuses, becomes a task
        // saying why. Its amounts are not also brought in loose below.
        var statementDocuments = Set<UUID>()
        if WorkProfile.persona(forCase: caseID)?.autoFillImportsStatements != false {
            do {
                let ledger = try await files.file.moneyLedger(caseID: caseID)
                statementDocuments = Set(ledger.statements.filter(\.isActive).compactMap(\.sourceVersionID))
                let record = try await InvestigationCaseRepository(database: db).fetch(caseID: caseID)
                let haveTasks = Set(try await files.caseTasks(caseID: caseID).map { $0.task.title.lowercased() })
                for d in try await files.file.moneyCaseDocuments(caseID: caseID).prefix(Self.autoFillLimit) where !statementDocuments.contains(d.id) {
                    let text = try await files.file.moneyDocumentText(caseID: caseID, document: d.id)
                    guard CaseMoneyStatementParser.problems(text).isEmpty, !CaseMoneyStatementParser.rows(text).isEmpty else { continue }
                    statementDocuments.insert(d.id)
                    let stated = CaseMoneyStatementParser.statedAccount(text)
                    let matches = stated.map { s in
                        ledger.accounts.filter { $0.isActive && CaseMoneyAccount.key($0.identifier, institution: nil) == CaseMoneyAccount.key(s, institution: nil) }
                    } ?? []
                    let account = matches.count == 1 ? matches.first : nil
                    let currency = CaseMoneyStatementParser.statedCurrency(text) ?? account?.currency
                    let preview = CaseMoneyStatementParser.preview(text, currency: currency)
                    var why: String?
                    if stated == nil { why = "it does not state its account number" }
                    else if matches.count > 1 { why = "its account number matches more than one account of the case" }
                    else if (currency ?? "").isEmpty { why = "it does not state its currency" }
                    else if preview.firstDay == nil || preview.lastDay == nil { why = "its rows give no period" }
                    if why == nil, let stated, let currency, let first = preview.firstDay, let last = preview.lastDay {
                        var request = CaseMoneyStatementImport(accountID: account?.id, periodStart: first, periodEnd: last, currency: currency,
                                                               text: text, fileName: d.name)
                        request.newAccountIdentifier = account == nil ? stated : nil
                        request.sourceVersionID = d.id
                        do {
                            let r = try await files.file.importStatement(caseID: caseID, request, actor: who)
                            if r.written, let statementID = r.statementID {
                                receipt.statements += 1
                                receipt.money += r.imported.count
                                await log(.statement, statementID, "Statement: \(d.name)")
                                for id in r.imported { await log(.money, id, "Statement row: \(d.name)") }
                                continue
                            }
                            why = r.summary
                        } catch {
                            why = error.localizedDescription
                        }
                    }
                    let title = "Import the statement: \(d.name)"
                    guard let why, let record, !haveTasks.contains(title.lowercased()) else { continue }
                    do {
                        let id = try await files.addTask(caseID: caseID, workspaceID: record.caseHeader.workspaceID, title: title,
                                                         detail: CaseAutoFillMark.pending + " — it reads as a bank statement but was not imported: \(why). Import it from Money ▸ From a case document…, where you choose what it leaves out.",
                                                         type: .action, assignee: nil, due: nil, actor: who)
                        receipt.tasks += 1
                        await log(.task, id, title)
                    } catch {
                        receipt.skipped.append("a statement task (\(error.localizedDescription))")
                    }
                }
            } catch {
                KalsmritikoshLog.app.error("Auto-fill statement step failed: \(String(describing: error), privacy: .public)")
                receipt.skipped.append("bank statements (\(error.localizedDescription))")
            }
        }

        // 4b. Amounts found (AI and rules) outside the statements, unclassified; then the AI's kinds.
        do {
            let existing = try await files.file.moneyLedger(caseID: caseID).records
            let found = await caseFoundAmounts(caseID: caseID, existing: existing).filter { f in f.sourceVersionID.map { !statementDocuments.contains($0) } ?? true }
            for f in found.prefix(Self.autoFillLimit) {
                do {
                    let id = try await files.file.recordMoney(caseID: caseID, f.input, actor: who)
                    receipt.money += 1
                    await log(.money, id, f.amountText)
                } catch {
                    receipt.skipped.append("\(f.amountText) (\(error.localizedDescription))")
                }
            }
        } catch {
            KalsmritikoshLog.app.error("Auto-fill money step failed: \(String(describing: error), privacy: .public)")
            receipt.skipped.append("money (\(error.localizedDescription))")
        }
        receipt.classified = await applyAIMoneyClassifications(caseID: caseID)

        // 5. The persona's own step (owner 2026-12-06): a lawyer's case documents get exhibit numbers, each with its SHA-256.
        if WorkProfile.persona(forCase: caseID)?.autoFillNumbersExhibits == true {
            do {
                let held = try await files.file.exhibits(caseID: caseID, includeWithdrawn: true)
                let numbered = Set(held.filter { $0.withdrawnAt == nil }.compactMap { $0.sourceRef?.uppercased() })
                for d in try await files.file.moneyCaseDocuments(caseID: caseID) where !numbered.contains(d.id.uuidString.uppercased()) {
                    let number = try await files.file.addExhibit(caseID: caseID, number: nil, description: d.name, sourceRef: d.id.uuidString,
                                                                 sha256: d.contentHash.isEmpty ? nil : d.contentHash, collectedBy: nil, collectedAt: nil,
                                                                 collectedWhere: nil, actor: who)
                    if let e = try await files.file.exhibits(caseID: caseID).first(where: { $0.number == number }) {
                        receipt.exhibits += 1
                        await log(.exhibit, e.id, "\(number) \(d.name)")
                    }
                }
            } catch {
                KalsmritikoshLog.app.error("Auto-fill exhibit step failed: \(String(describing: error), privacy: .public)")
                receipt.skipped.append("exhibit numbers (\(error.localizedDescription))")
            }
        }
        // 6. The AI's suggested next steps and questions for people (AF3): each a task of the case, never done for you.
        do {
            if let record = try await InvestigationCaseRepository(database: db).fetch(caseID: caseID) {
                let have = Set(try await files.caseTasks(caseID: caseID).map { $0.task.title.lowercased() })
                let wanted: [(String, ProfessionalTaskType)] = records.compactMap { r in
                    switch r.kind {
                    case .task where r.text.hasPrefix(CaseAIRecord.missingPrefix): return (r.text, .evidenceRequest)
                    case .task: return (r.text, .action)
                    case .question: return ("Ask: " + r.text, .followUp)   // l10n-exempt: stored task title (a record)
                    default: return nil
                    }
                }
                var seen = have
                for (title, type) in wanted.prefix(Self.autoFillLimit) where !seen.contains(title.lowercased()) {
                    seen.insert(title.lowercased())
                    do {
                        let id = try await files.addTask(caseID: caseID, workspaceID: record.caseHeader.workspaceID, title: String(title.prefix(300)),
                                                         detail: CaseAutoFillMark.pending + (type == .evidenceRequest
                                                             ? " — an evidence request to make: a case document refers to it and the case does not hold it."
                                                             : " (suggested by the AI's reading of the case)."),
                                                         type: type, assignee: nil, due: nil, actor: who)
                        receipt.tasks += 1
                        await log(.task, id, title)
                    } catch {
                        receipt.skipped.append("a task (\(error.localizedDescription))")
                    }
                }
            }
        } catch {
            KalsmritikoshLog.app.error("Auto-fill task step failed: \(String(describing: error), privacy: .public)")
            receipt.skipped.append("tasks (\(error.localizedDescription))")
        }

        // 6b. Documents that read like privileged material (AF3): a review task each — never a privilege mark, never sent.
        // Legal work only (persona walk 2026-12-07: for anyone else these tasks are noise).
        if WorkProfile.persona(forCase: caseID)?.autoFillChecksPrivilege == true { do {
            if let record = try await InvestigationCaseRepository(database: db).fetch(caseID: caseID) {
                let have = Set(try await files.caseTasks(caseID: caseID).map { $0.task.title.lowercased() })
                for d in try await files.file.moneyCaseDocuments(caseID: caseID).prefix(Self.autoFillLimit) {
                    let title = "Check for privilege: \(d.name)"
                    guard !have.contains(title.lowercased()) else { continue }
                    let text = try await files.file.moneyDocumentText(caseID: caseID, document: d.id)
                    guard let phrase = Self.privilegeWording(in: text) else { continue }
                    do {
                        let id = try await files.addTask(caseID: caseID, workspaceID: record.caseHeader.workspaceID, title: title,
                                                         detail: CaseAutoFillMark.pending + " — the document says “\(phrase)”. Decide whether it is privileged (Mark privileged…); nothing has been marked or sent.",
                                                         type: .review, assignee: nil, due: nil, actor: who)
                        receipt.tasks += 1
                        receipt.privilegeChecks += 1
                        await log(.task, id, title)
                    } catch {
                        receipt.skipped.append("a privilege check (\(error.localizedDescription))")
                    }
                }
            }
        } catch {
            KalsmritikoshLog.app.error("Auto-fill privilege step failed: \(String(describing: error), privacy: .public)")
        } }

        // 6c. The AI links the checked records to the investigator's issues (allegations): each link a passage on the issue's
        // grid, supporting or contrary, marked not reviewed. Only when the case has issues and the AI may read it.
        if let answers = investigationAnswers, OneAI.isSetUp {
            do {
                // D4: only issues the person has written and not yet decided — never a template's unfilled starter prompt
                // ("[Respondent] [conduct] … [date]"), which is a prompt to fill in, not a claim to find passages for.
                let allegations = try await files.file.allegations(caseID: caseID).filter(Self.autoFillLinksIssue)
                let usable = records.filter { ($0.kind == .fact || $0.kind == .event) && $0.quote?.isEmpty == false && $0.document != nil }
                if !allegations.isEmpty, !usable.isEmpty {
                    let issues = allegations.map { (label: $0.label, text: $0.text) }
                    if case .success(let links) = await answers.linkIssues(caseID: caseID, issues: issues, records: Array(usable.prefix(Self.autoFillLimit))) {
                        for link in links {
                            guard let a = allegations.first(where: { $0.label == link.issue }), let r = usable.first(where: { $0.id == link.recordID }),
                                  let object = r.document, let quote = r.quote,
                                  let version = try await files.file.sourceVersionToCite(objectID: object, caseID: caseID) else { continue }
                            do {
                                let (id, check) = try await files.linkEvidence(caseID: caseID, allegationID: a.id, evidenceRef: version.uuidString, label: r.text,
                                                                               stance: link.supports ? .supports : .contradicts,
                                                                               note: CaseAutoFillMark.pending + " (linked by the AI's reading)",
                                                                               passage: StudioEvidenceRef(sourceVersionID: version, objectID: object, quote: quote),
                                                                               origin: "autofill:\(r.id.uuidString)", actor: who)
                                guard check.support.isDocumentary else {
                                    try? await files.file.retractAllegationEvidence(caseID: caseID, id: id, actor: who)   // a quote that no longer verifies is not kept
                                    continue
                                }
                                receipt.issueLinks += 1
                                await log(.issueLink, id, "\(a.label): \(r.text)")
                            } catch {
                                continue   // already linked to that issue, or the issue is closed
                            }
                        }
                    }
                }
            } catch {
                KalsmritikoshLog.app.error("Auto-fill issue step failed: \(String(describing: error), privacy: .public)")
            }
        }

        // 7. The case's contradiction check (AF3): what it raises waits in Contradictions for the person's decision.
        if let desk = investigationContradictionGap {
            do { receipt.conflicts = try await desk.findContradictions(caseID: caseID).ruleFindings.count } catch {
                KalsmritikoshLog.app.error("Auto-fill contradiction check failed: \(String(describing: error), privacy: .public)")
            }
        }
        updateProcess(activity, done: 4)

        do { try await repo.finishRun(runID, summary: receipt.summary) } catch {
            KalsmritikoshLog.app.error("Auto-fill run not closed: \(String(describing: error), privacy: .public)")
        }
        // Owner decision 5 (map story, 2026-12-09) — the deterministic "Draw the story" pass after Auto-fill: the case's map
        // reads the case again and draws the new lines its records prove. No AI, nothing sent.
        CaseMapRulesPass.shared.request(caseID: caseID, after: "after Auto-fill")
        return .success(receipt)
    }

    /// Wording that marks a document as legal advice or privileged (common-law and civil-law usage, in English): the phrase
    /// found, or nil. A hint for review only.
    nonisolated static func privilegeWording(in text: String) -> String? {
        let phrases = ["attorney-client", "attorney client", "solicitor-client", "solicitor client", "legally privileged", "legal professional privilege",
                       "privileged and confidential", "privileged & confidential", "without prejudice", "attorney work product", "work product",
                       "litigation privilege", "legal advice", "advice of counsel", "prepared at the request of counsel"]
        let lower = text.lowercased()
        return phrases.first { lower.contains($0) }
    }

    /// "Undo this auto-fill": every record the run added is withdrawn through its own retract/withdraw (with the reason),
    /// then the run is marked undone. A record a person has since accepted is kept.
    func undoAutoFill(caseID: UUID, runID: UUID, actor: String) async -> Result<Int, CaseDocumentsAddFailure> {
        guard let db = database, let files = caseFiles else { return .failure(.init(reason: "The ledger isn't ready yet; nothing was undone.")) }
        let repo = CaseAutoFillRepository(database: db)
        let reason = "Auto-fill run undone"
        var withdrawn = 0, kept = 0
        do {
            let exhibits = try await files.file.exhibits(caseID: caseID)
            for item in try await repo.items(runID: runID) {
                if item.isAccepted { kept += 1; continue }
                do {
                    switch item.kind {
                    case .chronology: try await files.file.retractJournal(caseID: caseID, id: item.recordID, actor: actor)
                    case .person: try await files.file.retractPerson(caseID: caseID, id: item.recordID, actor: actor)
                    case .money: try await files.file.withdrawMoney(caseID: caseID, id: item.recordID, reason: reason, actor: actor)
                    case .exhibit:
                        if exhibits.contains(where: { $0.id == item.recordID }) { try await files.file.withdrawExhibit(caseID: caseID, id: item.recordID, actor: actor) }
                    case .task: try await files.setTaskStatus(caseID: caseID, taskID: item.recordID, to: .cancelled, actor: actor)
                    case .issueLink: try await files.file.retractAllegationEvidence(caseID: caseID, id: item.recordID, actor: actor)
                    case .statement: try await files.file.withdrawMoneyStatement(caseID: caseID, id: item.recordID, reason: reason, actor: actor)
                    }
                    withdrawn += 1
                } catch {
                    KalsmritikoshLog.app.error("Auto-fill undo: \(item.kind.rawValue, privacy: .public) not withdrawn: \(String(describing: error), privacy: .public)")
                }
            }
            try await repo.markUndone(caseID: caseID, runID: runID, by: actor)
        } catch {
            KalsmritikoshLog.app.error("Auto-fill undo failed: \(String(describing: error), privacy: .public)")
            return .failure(.init(reason: "The auto-fill could not be undone: \(error.localizedDescription)"))
        }
        if kept > 0 { KalsmritikoshLog.app.info("Auto-fill undo kept \(kept, privacy: .public) accepted item(s)") }
        return .success(withdrawn)
    }
}
