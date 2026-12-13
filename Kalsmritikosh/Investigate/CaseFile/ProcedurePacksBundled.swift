//
//  ProcedurePacksBundled.swift
//  Kalsmritikosh
//
//  CS4 (owner instructions 2026-12-10, Language and Country §5.3; Deep Engineering §4 "Worked change") — the two pilot packs
//  bundled with this build. Both are PILOTS: built from public sources, not yet reviewed by a practitioner (the owner arranges
//  that review). No official form is invented: a named source is linked to its public home, everything else is described
//  generically. Nothing here looks anything up: the CNR is checked for its shape only, as a format hint.
//
//    • Pilot A — India, a court-linked matter (lawyer · litigation).
//    • Pilot B — England and Wales, an investigation with enquiries and actions (investigator · policing or internal).
//
//  A new edition is ADDED beside the old one (never edited in place): a case keeps the edition it pinned.
//

import Foundation

public nonisolated enum ProcedurePacksBundled {

    public static let all: [ProcedurePack] = [indiaCourtLinkedMatter, englandWalesInvestigation]

    // MARK: Pilot A — India, court-linked matter

    // Pack ids, versions and scopes are shared with the iPhone/iPad app (SyncCore/CaseDomain/CaseJobRules.swift).
    public static let indiaCourtLinkedID = CaseProcedurePilotScope.indiaCourtLinked.packID
    public static let englandWalesID = CaseProcedurePilotScope.englandWalesInvestigation.packID

    static let cnrValidation = ProcedureValidation(
        pattern: "^[A-Z]{4}[0-9]{12}$", formatHintOnly: true,
        message: PackText("procedure.in.cnr.hint", "A CNR is usually 16 characters: four letters, then twelve digits. Checked for its shape only — the app never looks it up; keep the number exactly as the court gives it."))

    public static let indiaCourtLinkedMatter = ProcedurePack(
        packID: indiaCourtLinkedID, version: CaseProcedurePilotScope.indiaCourtLinked.version,
        name: PackText("procedure.in.name", "India — court-linked matter"),
        status: .pilot,
        scope: ProcedureScope(CaseProcedurePilotScope.indiaCourtLinked),
        effectiveFrom: ProcedurePack.day(2026, 12, 10), effectiveUntil: nil, reviewDue: ProcedurePack.day(2027, 6, 30),
        maintainer: "Investigations Made Easy — product owner (practitioner review to be arranged)",
        sources: [
            ProcedureSource(id: "in.ecourts", title: "eCourts Services, Government of India (CNR, case status, cause lists, orders)",
                            url: "https://services.ecourts.gov.in/", note: PackText("procedure.in.source.ecourts", "Where a CNR and a matter's orders are published. The app does not connect to it.")),
            ProcedureSource(id: "in.ecommittee", title: "e-Committee, Supreme Court of India (eCourts project)", url: "https://ecommitteesci.gov.in/", note: nil),
            ProcedureSource(id: "in.indiacode", title: "India Code (the Limitation Act, 1963, the Code of Civil Procedure, 1908 and other statutes)",
                            url: "https://www.indiacode.nic.in/", note: PackText("procedure.in.source.indiacode", "Check the current text of any statute a deadline rests on; the app calculates no limitation period.")),
        ],
        rules: [
            ProcedureRule(id: "in.cl.references", scope: ["lawyer.litigation"], sourceIDs: ["in.ecourts"], version: "1", ruleClass: .officeConvention,
                          authority: PackText("procedure.in.r1.authority", "This office's filing practice"),
                          text: PackText("procedure.in.r1.text", "Keep the CNR when the matter has one; a matter without one is found by its court case number, diary number or the party names as given."),
                          effect: PackText("procedure.in.r1.effect", "The CNR is optional; any of the references finds the matter."),
                          exceptionPolicy: PackText("procedure.in.r1.exception", "A number that does not look like a CNR is kept as typed, with a format hint.")),
            ProcedureRule(id: "in.cl.supplied", scope: ["lawyer.litigation"], sourceIDs: ["in.ecourts"], version: "1", ruleClass: .officeConvention,
                          authority: PackText("procedure.in.r2.authority", "The court's order or record"),
                          text: PackText("procedure.in.r2.text", "A date given in an order or a cause list is recorded as supplied, as written, with where it is said."),
                          effect: PackText("procedure.in.r2.effect", "Supplied dates are never changed by the app."),
                          exceptionPolicy: PackText("procedure.in.r2.exception", "A wrong entry is withdrawn with a reason and recorded again.")),
            ProcedureRule(id: "in.cl.reminder", scope: ["lawyer.litigation"], sourceIDs: ["in.indiacode"], version: "1", ruleClass: .optionalConvenience,
                          authority: PackText("procedure.in.r3.authority", "None — a help of this app"),
                          text: PackText("procedure.in.r3.text", "The app can calculate a reminder a number of days after a supplied date. A reminder is not a deadline."),
                          effect: PackText("procedure.in.r3.effect", "A calculated reminder shows its basis and can be corrected with a recorded reason."),
                          exceptionPolicy: PackText("procedure.in.r3.exception", "Court holidays, vacations, service and local orders are not counted; correct the reminder when they apply.")),
            ProcedureRule(id: "in.cl.confirmed", scope: ["lawyer.litigation"], sourceIDs: ["in.indiacode", "in.ecourts"], version: "1", ruleClass: .officialRequirement,
                          authority: PackText("procedure.in.r4.authority", "The court's order or the applicable law"),
                          text: PackText("procedure.in.r4.text", "A deadline is confirmed only by a person, who names its authority (the order or the law)."),
                          effect: PackText("procedure.in.r4.effect", "Only a named person can mark a date as a confirmed deadline; the app never does."),
                          exceptionPolicy: PackText("procedure.in.r4.exception", "None.")),
        ],
        assignments: [
            ProcedureAssignmentSpec(
                assignmentID: "lawyer.litigation", primaryScreen: "matterFile",
                primaryScreenLabel: PackText("procedure.in.screen", "Matter file — hearings, orders and dates"),
                terms: [
                    ProcedureTerm(id: "cnr", label: PackText("procedure.in.term.cnr", "Case Number Record of the eCourts system"), official: "CNR", aliases: ["CNR number", "Case Number Record"]),
                    ProcedureTerm(id: "causeList", label: PackText("procedure.in.term.causeList", "The court's list of matters for a day"), official: "Cause list", aliases: ["Daily cause list"]),
                    ProcedureTerm(id: "diaryNumber", label: PackText("procedure.in.term.diary", "The number given when papers are filed, before registration"), official: "Diary number", aliases: ["Diary No."]),
                    ProcedureTerm(id: "order", label: PackText("procedure.in.term.order", "A written direction of the court in the matter"), official: "Order", aliases: ["Interim order", "Daily order"]),
                ],
                fields: [
                    ProcedureField(id: "cnr", label: PackText("procedure.in.field.cnr", "CNR (optional)"), type: .identifier, required: false, repeatable: false,
                                   officialTerm: "CNR", validation: cnrValidation),
                    ProcedureField(id: "courtCaseNumber", label: PackText("procedure.in.field.caseNumber", "Court case number"), type: .identifier, required: false, repeatable: true, officialTerm: nil, validation: nil),
                    ProcedureField(id: "diaryNumber", label: PackText("procedure.in.field.diary", "Diary number"), type: .identifier, required: false, repeatable: true, officialTerm: "Diary number", validation: nil),
                    ProcedureField(id: "partyName", label: PackText("procedure.in.field.party", "Party name as given"), type: .partyName, required: false, repeatable: true, officialTerm: nil, validation: nil),
                    ProcedureField(id: "forum", label: PackText("procedure.in.field.forum", "Court"), type: .text, required: false, repeatable: false, officialTerm: nil, validation: nil),
                ],
                conventions: ProcedureConventions(
                    dates: PackText("procedure.in.conv.dates", "Orders usually write dates day-month-year (12.03.2026 or 12-03-2026); the date is kept as written."),
                    numbers: PackText("procedure.in.conv.numbers", "Amounts may use Indian grouping (12,34,567); the figure is kept as written."),
                    timeZone: "Asia/Kolkata"),
                transitions: [
                    ProcedureTransition(record: "hearing", from: "listed", to: "heard", by: ["advocate", "clerk"]),
                    ProcedureTransition(record: "date", from: "calculated", to: "corrected", by: ["advocate", "clerk"]),
                    ProcedureTransition(record: "date", from: "calculated", to: "confirmed", by: ["advocate"]),
                ],
                decisionMakers: [
                    ProcedureRole(id: "advocate", label: PackText("procedure.in.role.advocate", "Advocate responsible for the matter")),
                    ProcedureRole(id: "clerk", label: PackText("procedure.in.role.clerk", "Clerk or paralegal")),
                ],
                handoffs: [
                    ProcedureHandoff(id: "orderToAdvocate", from: "clerk", to: "advocate",
                                     what: PackText("procedure.in.handoff.order", "A recorded order and its calculated reminder go to the advocate, who confirms any deadline.")),
                ],
                requiredDocuments: [
                    ProcedureDocument(id: "orderCopy", label: PackText("procedure.in.doc.order", "The order as issued by the court (a certified copy where the matter needs one)"), ruleID: "in.cl.supplied"),
                ],
                outputs: [
                    ProcedureOutputTemplate(id: "in.cl.chronology", label: PackText("procedure.in.output.chronology", "Hearings and orders chronology"), version: "2"),
                    ProcedureOutputTemplate(id: "in.cl.dates", label: PackText("procedure.in.output.dates", "Dates schedule (supplied, calculated, confirmed)"), version: "2"),
                ],
                dateRules: [
                    ProcedureDateRule(id: "orderDate", kind: .supplied, label: PackText("procedure.in.date.order", "Order date (as the order gives it)"),
                                      basis: PackText("procedure.in.date.order.basis", "Written in the order"), ruleID: "in.cl.supplied"),
                    ProcedureDateRule(id: "hearingDate", kind: .supplied, label: PackText("procedure.in.date.hearing", "Hearing date (as listed)"),
                                      basis: PackText("procedure.in.date.hearing.basis", "Given by the cause list or the order"), ruleID: "in.cl.supplied"),
                    ProcedureDateRule(id: "reminder", kind: .calculated, label: PackText("procedure.in.date.reminder", "Reminder (calculated)"),
                                      basis: PackText("procedure.in.date.reminder.basis", "%1$@ days after the order dated %2$@ (supplied). A reminder only: court holidays, vacations and service are not counted."),
                                      ruleID: "in.cl.reminder"),
                    ProcedureDateRule(id: "deadline", kind: .confirmed, label: PackText("procedure.in.date.deadline", "Deadline (confirmed by a person)"),
                                      basis: PackText("procedure.in.date.deadline.basis", "Confirmed by %1$@ under %2$@"), ruleID: "in.cl.confirmed"),
                ],
                testCases: [
                    ProcedureTestCase(id: "in.cl.t1", title: "The same matter in Hindi and English keeps its matter id, CNR, history, authority and workflow", suite: "ProcedurePilotTests"),
                    ProcedureTestCase(id: "in.cl.t2", title: "Supplied, calculated and confirmed dates stay distinct; a correction is recorded with its reason", suite: "ProcedurePilotTests"),
                    ProcedureTestCase(id: "in.cl.t3", title: "A CNR of the wrong shape is kept with a format hint, never refused or looked up", suite: "ProcedurePackTests"),
                ]),
        ],
        deviations: [
            PackText("procedure.in.dev.references", "optional CNR and other matter references"),
            PackText("procedure.in.dev.hearings", "hearings and orders in a chronology"),
            PackText("procedure.in.dev.dates", "supplied dates, calculated reminders and confirmed deadlines kept apart"),
        ])

    // MARK: Pilot B — England and Wales, enquiries and actions

    public static let englandWalesInvestigation = ProcedurePack(
        packID: englandWalesID, version: CaseProcedurePilotScope.englandWalesInvestigation.version,
        name: PackText("procedure.ew.name", "England and Wales — investigation with enquiries and actions"),
        status: .pilot,
        scope: ProcedureScope(CaseProcedurePilotScope.englandWalesInvestigation),
        effectiveFrom: ProcedurePack.day(2026, 12, 10), effectiveUntil: nil, reviewDue: ProcedurePack.day(2027, 6, 30),
        maintainer: "Investigations Made Easy — product owner (practitioner review to be arranged)",
        sources: [
            ProcedureSource(id: "ew.college", title: "College of Policing — Conducting effective investigations",
                            url: "https://www.college.police.uk/guidance/conducting-effective-investigations/understanding-process-your-role-and-obligations", note: nil),
            ProcedureSource(id: "ew.cpia", title: "Criminal Procedure and Investigations Act 1996 and its Code of Practice",
                            url: "https://www.legislation.gov.uk/ukpga/1996/25/contents",
                            note: PackText("procedure.ew.source.cpia", "Applies to criminal investigations; an internal investigation follows it only as good practice.")),
            ProcedureSource(id: "ew.acas", title: "Acas — guidance on workplace investigations", url: "https://www.acas.org.uk/", note: nil),
        ],
        rules: [
            ProcedureRule(id: "ew.reasonableLines", scope: ["investigator.policing"], sourceIDs: ["ew.cpia", "ew.college"], version: "1", ruleClass: .officialRequirement,
                          authority: PackText("procedure.ew.r1.authority", "Criminal Procedure and Investigations Act 1996 Code of Practice"),
                          text: PackText("procedure.ew.r1.text", "Pursue all reasonable lines of enquiry, whether they point towards or away from the suspect."),
                          effect: PackText("procedure.ew.r1.effect", "An enquiry is closed only with a disposition that says what was reviewed and why."),
                          exceptionPolicy: PackText("procedure.ew.r1.exception", "None; a line not pursued is recorded with the reason in the decision log.")),
            ProcedureRule(id: "ew.recordRetain", scope: ["investigator.policing", "investigator.internal"], sourceIDs: ["ew.cpia", "ew.acas"], version: "1", ruleClass: .officialRequirement,
                          authority: PackText("procedure.ew.r2.authority", "CPIA 1996 Code of Practice (policing); the employer's procedure (internal)"),
                          text: PackText("procedure.ew.r2.text", "Record and keep the material obtained, including what was asked for and not received."),
                          effect: PackText("procedure.ew.r2.effect", "A partial return stays linked to its request and shows the items still missing."),
                          exceptionPolicy: PackText("procedure.ew.r2.exception", "For an internal investigation this is the employer's policy, not the Act.")),
            ProcedureRule(id: "ew.actionCycle", scope: ["investigator.policing", "investigator.internal"], sourceIDs: ["ew.college"], version: "1", ruleClass: .officeConvention,
                          authority: PackText("procedure.ew.r3.authority", "Investigation team practice"),
                          text: PackText("procedure.ew.r3.text", "An action is raised, allocated, returned with its result and reviewed. Returning an action never closes its enquiry."),
                          effect: PackText("procedure.ew.r3.effect", "The enquiry stays open until its responsible person records a disposition."),
                          exceptionPolicy: PackText("procedure.ew.r3.exception", "An action that will not be done is recorded as an exception with its reason.")),
            ProcedureRule(id: "ew.disposition", scope: ["investigator.policing", "investigator.internal"], sourceIDs: ["ew.college"], version: "1", ruleClass: .officeConvention,
                          authority: PackText("procedure.ew.r4.authority", "Investigation team practice"),
                          text: PackText("procedure.ew.r4.text", "Only the person responsible for an enquiry records its disposition — or someone records that person's decision with its source."),
                          effect: PackText("procedure.ew.r4.effect", "A disposition names who decided, who recorded it and, for a decision made elsewhere, its source."),
                          exceptionPolicy: PackText("procedure.ew.r4.exception", "None.")),
            ProcedureRule(id: "ew.decisionLog", scope: ["investigator.policing", "investigator.internal"], sourceIDs: ["ew.college"], version: "1", ruleClass: .officeConvention,
                          authority: PackText("procedure.ew.r5.authority", "Investigation team practice"),
                          text: PackText("procedure.ew.r5.text", "Key decisions are recorded in a decision log with the reason, who decided and when."),
                          effect: PackText("procedure.ew.r5.effect", "The decision log lists dispositions, reopenings and other decisions in order."),
                          exceptionPolicy: PackText("procedure.ew.r5.exception", "None.")),
            ProcedureRule(id: "ew.targets", scope: ["investigator.policing", "investigator.internal"], sourceIDs: [], version: "1", ruleClass: .optionalConvenience,
                          authority: PackText("procedure.ew.r6.authority", "None — a help of this app"),
                          text: PackText("procedure.ew.r6.text", "Target dates on actions are your targets, not legal deadlines."),
                          effect: PackText("procedure.ew.r6.effect", "Targets are labelled as targets."),
                          exceptionPolicy: PackText("procedure.ew.r6.exception", "None.")),
        ],
        assignments: [policingSpec("investigator.policing"), policingSpec("investigator.internal")],
        deviations: [
            PackText("procedure.ew.dev.enquiries", "lines of enquiry, each with several actions"),
            PackText("procedure.ew.dev.cycle", "actions raised, allocated, returned and reviewed"),
            PackText("procedure.ew.dev.open", "an enquiry stays open until its responsible person records a disposition"),
            PackText("procedure.ew.dev.log", "a decision log"),
        ])

    static func policingSpec(_ assignment: String) -> ProcedureAssignmentSpec {
        let policing = assignment == "investigator.policing"
        return ProcedureAssignmentSpec(
            assignmentID: assignment, primaryScreen: "investigationPlan",
            primaryScreenLabel: PackText("procedure.ew.screen", "Investigation plan — enquiries and actions"),
            terms: [
                policing
                    ? ProcedureTerm(id: "enquiry", label: PackText("procedure.ew.term.enquiry", "A question the investigation must answer, with the work that answers it"),
                                    official: "Line of enquiry", aliases: ["LOE", "Enquiry"])
                    : ProcedureTerm(id: "enquiry", label: PackText("procedure.ew.term.lead", "A question the investigation must answer, with the work that answers it"),
                                    official: "Investigative lead", aliases: ["Line of enquiry", "Lead"]),
                ProcedureTerm(id: "action", label: PackText("procedure.ew.term.action", "A piece of work raised for an enquiry and allocated to someone"), official: "Action", aliases: ["Task"]),
                ProcedureTerm(id: "result", label: PackText("procedure.ew.term.result", "What the person doing the action hands back"), official: "Result", aliases: ["Return"]),
                ProcedureTerm(id: "decisionLog", label: PackText("procedure.ew.term.log", "The record of key decisions and their reasons"),
                              official: policing ? "Decision log" : "Decision log", aliases: policing ? ["Policy file", "Policy book"] : ["Decision record"]),
            ],
            fields: [
                ProcedureField(id: "question", label: PackText("procedure.ew.field.question", "Question"), type: .text, required: true, repeatable: false, officialTerm: nil, validation: nil),
                ProcedureField(id: "whyItMatters", label: PackText("procedure.ew.field.why", "Why it matters"), type: .text, required: true, repeatable: false, officialTerm: nil, validation: nil),
                ProcedureField(id: "competingAccount", label: PackText("procedure.ew.field.competing", "Competing account"), type: .text, required: false, repeatable: false, officialTerm: nil, validation: nil),
                ProcedureField(id: "responsible", label: PackText("procedure.ew.field.responsible", "Responsible person"), type: .person, required: true, repeatable: false, officialTerm: nil, validation: nil),
            ],
            conventions: ProcedureConventions(
                dates: PackText("procedure.ew.conv.dates", "Dates are written day month year (12 March 2026); times in UK time."),
                numbers: PackText("procedure.ew.conv.numbers", "Amounts in pounds sterling unless the source says otherwise; kept as written."),
                timeZone: "Europe/London"),
            transitions: [
                ProcedureTransition(record: "action", from: "raised", to: "allocated", by: ["responsible", "allocator"]),
                ProcedureTransition(record: "action", from: "allocated", to: "returned", by: ["investigator"]),
                ProcedureTransition(record: "action", from: "returned", to: "reviewed", by: ["reviewer", "responsible"]),
                ProcedureTransition(record: "action", from: "returned", to: "returnedForRevision", by: ["reviewer", "responsible"]),
                ProcedureTransition(record: "enquiry", from: "open", to: "disposed", by: ["responsible"]),
                ProcedureTransition(record: "enquiry", from: "disposed", to: "open", by: ["responsible"]),
            ],
            decisionMakers: [
                ProcedureRole(id: "responsible", label: policing ? PackText("procedure.ew.role.sio", "Senior investigating officer or the officer responsible")
                                                             : PackText("procedure.ew.role.lead", "Investigation lead")),
                ProcedureRole(id: "allocator", label: PackText("procedure.ew.role.allocator", "Person allocating actions")),
                ProcedureRole(id: "investigator", label: PackText("procedure.ew.role.investigator", "Person doing the action")),
                ProcedureRole(id: "reviewer", label: PackText("procedure.ew.role.reviewer", "Reviewer of results")),
            ],
            handoffs: [
                ProcedureHandoff(id: "allocate", from: "allocator", to: "investigator", what: PackText("procedure.ew.handoff.allocate", "The action, its purpose and expected result")),
                ProcedureHandoff(id: "return", from: "investigator", to: "reviewer", what: PackText("procedure.ew.handoff.return", "The result with the material examined, and what is still missing")),
                ProcedureHandoff(id: "dispose", from: "reviewer", to: "responsible", what: PackText("procedure.ew.handoff.dispose", "The reviewed results of the enquiry, for a disposition")),
            ],
            requiredDocuments: [
                ProcedureDocument(id: "result", label: PackText("procedure.ew.doc.result", "Each action's result with the material it examined"), ruleID: "ew.recordRetain"),
                ProcedureDocument(id: "disposition", label: PackText("procedure.ew.doc.disposition", "Each enquiry's disposition with its rationale"), ruleID: "ew.disposition"),
            ],
            outputs: [
                ProcedureOutputTemplate(id: "gb-ew.register", label: PackText("procedure.ew.output.register", "Enquiry and action register"), version: "2"),
                ProcedureOutputTemplate(id: "gb-ew.decisionLog", label: PackText("procedure.ew.output.log", "Decision log"), version: "2"),
            ],
            dateRules: [
                ProcedureDateRule(id: "target", kind: .supplied, label: PackText("procedure.ew.date.target", "Target date (yours, not a legal deadline)"),
                                  basis: PackText("procedure.ew.date.target.basis", "Set by the person allocating the action"), ruleID: "ew.targets"),
            ],
            testCases: [
                ProcedureTestCase(id: "ew.t1", title: "Returning one action leaves the enquiry open until its responsible person records a disposition", suite: "ProcedurePilotTests"),
                ProcedureTestCase(id: "ew.t2", title: "A partial return links to its evidence request and shows the missing item", suite: "ProcedurePilotTests"),
                ProcedureTestCase(id: "ew.t3", title: "Map and register show the same enquiry and action ids and open counts after a restart", suite: "ProcedurePilotTests"),
            ])
    }
}
