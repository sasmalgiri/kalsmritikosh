//
//  WorkCenterEngine.swift
//  Kalsmritikosh
//
//  WORK-CENTER — the SAP-style guided workflow engine, ported from the
//  owner's maxmailin Work Center (owner request 2026-08-17) and adapted to
//  THIS project's personas and surfaces. The pattern: a workflow is a
//  numbered DOCUMENT (WF-2026-0001) whose ordered operations each capture
//  typed form fields (with per-field help), are guarded by STATUS GATES
//  (defensibility holes become structurally impossible, with plain-language
//  locked reasons), launch the REAL surface where the work happens, and —
//  on confirmation — post their own numbered document (IMP/RPT/PRD/…) so
//  every completed step is quotable and findable later.
//
//  This file is PURE model + policy (no store, no UI) — gate evaluation,
//  field validation, and the five built-in recipes grounded in canonical
//  frameworks (NIST 800-86, EDRM, ICIJ-style verification, systematic
//  review, personal records lifecycle). Persistence lives in
//  WorkCenterRepository over the single ledger (migration v105).
//

import Foundation
import os

// MARK: - Fields

public nonisolated struct WCField: Identifiable, Equatable, Sendable {
    public enum Kind: String, Equatable, Sendable, Codable { case text, longText, number, choice, bool, date, dateRange }
    public var id: String { key }
    public let key: String
    public let label: String
    public let kind: Kind
    /// The per-field help text shown under the input — the "why" of the field.
    public let help: String
    public var placeholder: String = ""
    public var required: Bool = false
    /// Display text of the choices, in order (what the person reads). For an
    /// explicit job definition these are the translated labels of `choices`;
    /// for the five curated recipes they double as the stored values.
    public var options: [String] = []
    /// Semantic assertion: the step cannot confirm until this field holds
    /// EXACTLY this STORED value (a choice ID such as "complete", or "Yes" for
    /// a checkbox). Distinct from `required`, which only demands a non-empty
    /// answer — a recorded negative must still block the SOP from advancing.
    public var mustEqual: String? = nil
    /// CS1 — the allowed choices with their STABLE stored IDs (display text
    /// separate). Empty for curated recipes, whose `options` are stored as-is.
    public var choices: [WCChoice] = []

    /// The choices a picker offers: the explicit ones, or the curated options
    /// (stored value = display text) when the field has none.
    public var choiceList: [WCChoice] {
        choices.isEmpty ? options.map { WCChoice(id: $0, label: $0) } : choices
    }

    /// The stable stored value a recorded value denotes. A value recorded
    /// before CS1 (the English option text) maps to its choice ID; an ID, a
    /// checkbox value or free text is returned unchanged. Never matches
    /// translated display text — only IDs and the recorded legacy values.
    public func storedValue(_ raw: String) -> String {
        let v = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !choices.isEmpty, !v.isEmpty else { return v }
        if choices.contains(where: { $0.id == v }) { return v }
        return choices.first { $0.legacyValues.contains(v) }?.id ?? v
    }

    /// What to show for a stored value: the choice's local text, Yes/No in
    /// the local language, or the value itself.
    public func displayValue(_ raw: String) -> String {
        let v = storedValue(raw)
        if kind == .bool {
            if v == WCChoice.yes { return WCTextSource.bundle.yes }
            if v == WCChoice.no { return WCTextSource.bundle.no }
        }
        return choices.first { $0.id == v }?.label ?? v
    }
}

/// CS1 — one allowed answer of a choice field: the STABLE value that is stored
/// and compared (`id`), the text the person reads (`label`, already resolved
/// through its translation key), and the values recorded before stable IDs
/// existed (the English option text), which still denote this choice.
public nonisolated struct WCChoice: Equatable, Sendable, Identifiable {
    public let id: String
    public let label: String
    public var legacyValues: [String] = []

    /// The stored values of a checkbox field (unchanged since v105 — they are
    /// storage tokens; the person reads them in the local language).
    public static let yes = "Yes"
    public static let no = "No"
}

// MARK: - Operations & gates

public nonisolated struct WCOperation: Identifiable, Equatable, Sendable {
    public var id: Int { seq }
    public let seq: Int
    public let key: String
    public let title: String
    /// One-line hint shown on the step rail and header.
    public let hint: String
    /// The document-type CODE this step posts on confirmation (nil = record-only).
    public let postsDocType: String?
    /// The surface where the user DOES this step's work (a RootView
    /// Destination rawValue — resolved by the UI, kept as a string here so
    /// the engine stays layering-clean).
    public var launchesSurface: String? = nil
    public var fields: [WCField] = []
    /// Preconditions that must hold before this step may be confirmed.
    public var gates: [WCGate] = []
    /// CS1 — the STABLE identity of this step ("inv.case-intake.scope"), kept
    /// when steps are added, skipped or reordered in a later revision. Nil for
    /// the five curated recipes (their steps never change order).
    public var operationID: String? = nil
}

public nonisolated struct WCGate: Equatable, Sendable {
    public enum Rule: Equatable, Sendable {
        case operationConfirmed(seq: Int)
        case fieldPresent(seq: Int, key: String)
        /// `value` is a STORED value (a choice ID, or "Yes" for a checkbox) — never display text.
        case fieldEquals(seq: Int, key: String, value: String)
    }
    public let rule: Rule
    /// Plain-language reason shown while the gate is closed.
    public let reason: String
    /// CS1 — values recorded before stable choice IDs existed that denote the
    /// same choice as `fieldEquals.value` (the English option text). Never
    /// translated text.
    public var equivalentValues: [String] = []
}

/// Pure gate evaluation — unit-tested, no store/UI.
public nonisolated enum WCGatePolicy {
    public struct RunState: Sendable {
        public let confirmed: Set<Int>
        public let fieldValues: [Int: [String: String]]
        public init(confirmed: Set<Int>, fieldValues: [Int: [String: String]]) {
            self.confirmed = confirmed; self.fieldValues = fieldValues
        }
    }

    /// The reasons this operation is currently locked (empty = open).
    public static func lockedReasons(_ op: WCOperation, state: RunState) -> [String] {
        op.gates.compactMap { gate in
            let satisfied: Bool
            switch gate.rule {
            case .operationConfirmed(let seq):
                satisfied = state.confirmed.contains(seq)
            case .fieldPresent(let seq, let key):
                satisfied = !((state.fieldValues[seq]?[key] ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            case .fieldEquals(let seq, let key, let value):
                // Stable stored values only: the choice ID (or a value recorded
                // before IDs existed that denotes it). Display text never opens a gate.
                let got = (state.fieldValues[seq]?[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                satisfied = got == value || gate.equivalentValues.contains(got)
            }
            return satisfied ? nil : gate.reason
        }
    }
}

/// Pure validation — required fields must be non-empty. Returns missing labels.
public nonisolated enum WCFieldValidation {
    public static func missingRequired(_ fields: [WCField], values: [String: String]) -> [String] {
        fields.filter(\.required)
            .filter { (values[$0.key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .map(\.label)
    }

    /// Semantic assertions — fields whose recorded value must EQUAL a specific
    /// affirmative before the step may confirm. `required` alone accepts any
    /// non-empty answer, so "Incomplete" would pass; these do not. Returns
    /// human-readable reasons (empty = all satisfied).
    public static func unsatisfiedAssertions(_ fields: [WCField], values: [String: String]) -> [String] {
        fields.compactMap { f in
            guard let want = f.mustEqual else { return nil }
            // Compare STORED values (choice IDs); show the person local text.
            let raw = (values[f.key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let got = f.storedValue(raw)
            return got == want ? nil
                : "“\(f.label)” must be “\(f.displayValue(want))” before this step can confirm\(raw.isEmpty ? "" : " — recorded: “\(f.displayValue(raw))”")."
        }
    }
}

// MARK: - Definitions

public nonisolated struct WCWorkflowDefinition: Identifiable, Equatable, Sendable {
    public let defID: String
    public let name: String
    /// Persona label this recipe is tuned for (informational — any persona may run any recipe).
    public let persona: String
    /// One-line purpose shown on the catalog card.
    public let purpose: String
    public let operations: [WCOperation]
    public var id: String { defID }
    /// CS1 — the definition revision a run pins (1 for the curated recipes and
    /// for every job's baseline definition).
    public var revision: Int = 1
    /// CS1 — the stable persona job id ("inv.case-intake") for a job workflow.
    public var jobID: String? = nil
    /// CS1 — the persona application id ("com.kalsmritikosh.persona.lawyer").
    public var personaID: String? = nil
    /// CS1 — the JobDocumentation row (coverage-matrix id, e.g. "INV-01"), or nil.
    public var documentationID: String? = nil
    /// CS1 — what completes this job: the numbered document or the recorded decision.
    public var completion: WCCompletionEvidence? = nil

    /// The step with this stable operation id.
    public func operation(id: String) -> WCOperation? { operations.first { $0.operationID == id } }
}

/// CS1 — what completes a job workflow: a numbered work product posted by a
/// step, or (for jobs that post nothing) the recorded decision of its last step.
public nonisolated struct WCCompletionEvidence: Equatable, Sendable, Codable {
    public enum Kind: String, Equatable, Sendable, Codable { case document, decision }
    public let kind: Kind
    /// The operation whose confirmation completes the job.
    public let operation: String
    /// The document-type code posted (document kind only).
    public var docType: String? = nil
}

// MARK: - Document numbering (pure formatting; counters live in the ledger)

public nonisolated enum WCDocumentNumber {
    /// SAP-style: TYPE-YEAR-#### (WF-2026-0012).
    public static func format(type: String, year: Int, sequence: Int) -> String {
        String(format: "%@-%d-%04d", type.uppercased(), year, sequence)
    }
}

/// Display metadata for the document-type codes the recipes post.
public nonisolated enum WCDocType {
    /// The local name of a document type (translation key `wc.docType.<CODE>`, English default below).
    public static func displayName(_ code: String) -> String {
        let english = englishName(code)
        guard english != code else { return code }
        return WCTextSource.bundle.lookup("wc.docType.\(code)", english)
    }

    static func englishName(_ code: String) -> String {
        switch code {
        case "WF":  return "Workflow Run"
        case "IMP": return "Intake"
        case "PRS": return "Preservation"
        case "RPT": return "Report"
        case "PRD": return "Production"
        case "PUB": return "Publication Package"
        case "EDN": return "Edition"
        case "ARC": return "Archive Pack"
        case "VAR": return "Variant"
        case "EXP": return "Export"
        case "INT": return "Interview / Statement"
        case "REQ": return "Records Request"
        case "LOG": return "Research Log Entry"
        case "CAL": return "Content Calendar Entry"
        case "SVL": return "Surveillance Log Entry"
        case "ALG": return "Allegation & Finding"
        default:    return code
        }
    }
    public static func icon(_ code: String) -> String {
        switch code {
        case "WF":  return "point.3.filled.connected.trianglepath.dotted"
        case "IMP": return "square.and.arrow.down"
        case "PRS": return "checkmark.shield"
        case "RPT": return "doc.badge.clock"
        case "PRD": return "shippingbox"
        case "PUB": return "newspaper"
        case "EDN": return "text.book.closed"
        case "ARC": return "archivebox"
        case "VAR": return "square.stack.3d.up"
        case "EXP": return "square.and.arrow.up"
        case "INT": return "person.wave.2"
        case "REQ": return "envelope.badge.clock"
        case "LOG": return "magnifyingglass.circle"
        case "CAL": return "calendar.badge.clock"
        case "SVL": return "binoculars"
        case "ALG": return "scalemass"
        default:    return "doc"
        }
    }
}

// MARK: - The catalog — five recipes in THIS project's domain

public nonisolated enum WCCatalog {

    public static var all: [WCWorkflowDefinition] {
        [evidenceIntake, production, storyBuild, systematicReview, lifeRecords]
    }

    /// One guided workflow for EVERY launchable persona job (all 10 personas),
    /// each resolved from its EXPLICIT definition (CS1: WCJobDefinitions — stable
    /// operation IDs, typed fields, choice IDs, destinations; display text through
    /// translation keys). Kept OUT of `all` so the Work Center home still shows the
    /// five curated recipes; these are launched from the job itself. A launchable
    /// job without an explicit definition gets NO workflow (fail-closed; the CS1
    /// suites require every launchable job to have one) — nothing is inferred from prose.
    public static let jobWorkflows: [WCWorkflowDefinition] =
        PersonaJobCatalogComposer.allJobs.compactMap(WCJobWorkflowFactory.make)

    /// Resolve a definition by id at its CURRENT revision — a curated recipe OR a job workflow.
    public static func definition(_ defID: String) -> WCWorkflowDefinition? {
        all.first { $0.defID == defID } ?? jobWorkflows.first { $0.defID == defID }
    }

    /// Resolve a definition at a specific revision (CS1). Curated recipes have only
    /// revision 1; a job keeps every revision a recorded run may be pinned to.
    public static func definition(_ defID: String, revision: Int) -> WCWorkflowDefinition? {
        if let curated = all.first(where: { $0.defID == defID }) {
            return revision == curated.revision ? curated : nil
        }
        if let current = jobWorkflows.first(where: { $0.defID == defID }), current.revision == revision {
            return current
        }
        guard let jobID = WCJobWorkflowFactory.jobID(forDefID: defID),
              let spec = WCJobDefinitions.spec(forJobID: jobID) else { return nil }
        return WCJobDefinitions.resolve(spec, revision: revision)
    }

    /// The definition a recorded run was started on (its pinned revision; runs
    /// recorded before CS1 are revision 1). Never silently the newer revision.
    public static func definition(for run: WCDocument) -> WCWorkflowDefinition? {
        guard let defID = run.defID else { return nil }
        return definition(defID, revision: run.defRevision ?? 1)
    }

    /// The guided workflow for a launchable persona job, resolved by its stable job ID.
    public static func jobWorkflow(forJob job: PersonaJob) -> WCWorkflowDefinition? {
        let id = WCJobWorkflowFactory.defID(forJobKey: job.id)
        return jobWorkflows.first { $0.defID == id }
    }

    // Builders (same helpers as the source system).
    private static func op(_ seq: Int, _ key: String, _ title: String, _ hint: String,
                           posts doc: String? = nil, launches: String? = nil,
                           _ fields: [WCField] = [], gates: [WCGate] = []) -> WCOperation {
        WCOperation(seq: seq, key: key, title: title, hint: hint,
                    postsDocType: doc, launchesSurface: launches, fields: fields,
                    gates: afterPrevious(seq) + gates)
    }
    /// The default sequential gate: each step waits on the one before it.
    private static func afterPrevious(_ seq: Int) -> [WCGate] {
        seq <= 1 ? [] : [WCGate(rule: .operationConfirmed(seq: seq - 1),
                                reason: "Finish step \(seq - 1) first.")]
    }
    private static func f(_ key: String, _ label: String, _ kind: WCField.Kind, _ help: String,
                          placeholder: String = "", required: Bool = false,
                          options: [String] = []) -> WCField {
        WCField(key: key, label: label, kind: kind, help: help,
                placeholder: placeholder, required: required, options: options)
    }

    /// Investigator — NIST 800-86 style intake-to-report over the ledger.
    public static let evidenceIntake = WCWorkflowDefinition(
        defID: "builtin.investigator.intake", name: "Evidence Intake & Review",
        persona: "Investigator",
        purpose: "Take in a document set as evidence and work it end to end — receive, preserve, examine, analyze, report — with the chain of custody written for you.",
        operations: [
            op(1, "receive", "Receive & Identify",
               "Record the matter and custodian; ingest the source. Posts an Intake document.",
               posts: "IMP", launches: "sources", [
                f("caseNumber", "Case / Matter number", .text,
                  "Links this evidence to the investigation. Use your own case-numbering scheme.",
                  placeholder: "CASE-2026-0001", required: true),
                f("custodian", "Custodian / owner", .text,
                  "Whose documents or account this evidence came from.",
                  placeholder: "j.doe@corp.com", required: true),
                f("sourceLocation", "Source location", .text,
                  "Where the data resided — folder, device, mailbox, cloud tenant.",
                  placeholder: "Shared drive / Documents"),
                f("receivedOn", "Received on", .date,
                  "The date the material came into your custody — anchors the chain."),
                f("purpose", "Purpose of collection", .longText,
                  "Why this evidence is being collected — the authority or request behind it."),
               ]),
            op(2, "preserve", "Preserve & Verify",
               "The vault hashes every source (SHA-256); verify the custody chain is intact.",
               launches: "audit", [
                f("method", "Acquisition method", .choice,
                  "How the material entered the ledger without altering the source.",
                  required: true,
                  options: ["In-place ingest (watched folder)", "Copy into vault", "Export from cloud/service", "Device transfer"]),
                f("integrityChecked", "Integrity chain verified", .bool,
                  "Turn on after running Verify integrity on the Audit screen — the tamper-evident seal over custody."),
                f("sealNote", "Seal / storage note", .text,
                  "Where the originals are kept and how they're protected."),
               ]),
            op(3, "examine", "Examine & Code",
               "Review facts, set statuses, flag items of interest.",
               launches: "findings", [
                f("itemsOfInterest", "Items of interest", .number,
                  "How many facts/documents you flagged as relevant this pass."),
                f("codingNotes", "Examination notes", .longText,
                  "What you looked for and what stood out — the examiner's contemporaneous notes."),
               ]),
            op(4, "analyze", "Analyze",
               "Work the connections, contradictions, and gaps across the set.",
               launches: "connections", [
                f("findingsSummary", "Findings summary", .longText,
                  "The threads, conflicts, and gaps this analysis surfaced."),
                f("anomalies", "Anomalies present", .bool,
                  "Turn on if the set shows tampering, missing records, or timeline anomalies worth noting."),
               ]),
            op(5, "report", "Document & Report",
               "Assemble the cited report for the case file. Posts a Report document.",
               posts: "RPT", launches: "handoff", [
                f("findings", "Findings summary", .longText,
                  "The conclusions this run supports — written for the case file, cited to evidence.",
                  required: true),
               ], gates: [
                WCGate(rule: .fieldPresent(seq: 2, key: "method"),
                       reason: "Record the acquisition method in Preserve & Verify — a report can't rest on unverified custody."),
               ]),
        ])

    /// Lawyer — EDRM-style review-to-production with the privilege gate.
    public static let production = WCWorkflowDefinition(
        defID: "builtin.lawyer.production", name: "Production Run",
        persona: "Lawyer / Professional Reviewer",
        purpose: "Review a document set, log privilege, redact, and produce — with the privilege log enforced before anything leaves.",
        operations: [
            op(1, "assemble", "Assemble Set",
               "Scope the matter and the documents under review.",
               launches: "sources", [
                f("matter", "Matter name", .text,
                  "The litigation or matter this production serves.",
                  placeholder: "Acme v. Roe", required: true),
                f("requestNo", "Request / RFP reference", .text,
                  "The discovery request this responds to."),
                f("reviewer", "Reviewer", .text,
                  "Who is coding this set (goes on the defensibility record)."),
               ]),
            op(2, "review", "Review & Code",
               "Responsive / non-responsive; set fact statuses.",
               launches: "review", [
                f("responsive", "Responsive count", .number,
                  "Documents coded responsive to the request."),
                f("confidentiality", "Confidentiality designation", .choice,
                  "Highest confidentiality applied in this set.",
                  options: ["None", "Confidential", "Highly Confidential — AEO"]),
               ]),
            op(3, "privilege", "Privilege Log",
               "Annotate every privileged document — the defensibility gate.",
               launches: "review", [
                f("privCount", "Privileged count", .number,
                  "Documents withheld as privileged."),
                f("privBasis", "Privilege basis", .choice,
                  "The ground for withholding — recorded in the privilege log.",
                  options: ["Attorney-Client", "Work Product", "Both", "Not applicable"]),
                f("logComplete", "Privilege log complete", .bool,
                  "Turn on only when every privileged doc has an annotation explaining the basis."),
               ]),
            op(4, "redact", "Redact & Validate",
               "Apply and validate redactions before anything is produced.",
               launches: "handoff", [
                f("redactions", "Redactions applied", .number,
                  "How many documents required redaction."),
                f("redactionValidated", "Redaction validated", .bool,
                  "Turn on after text + visual redaction validation passes."),
               ]),
            op(5, "produce", "Produce",
               "Export the cited production set — report == receipt. Posts a Production document.",
               posts: "PRD", launches: "handoff", [
                f("productionName", "Production set name", .text,
                  "Label for this production volume.", placeholder: "PROD001", required: true),
               ], gates: [
                WCGate(rule: .fieldEquals(seq: 3, key: "logComplete", value: "Yes"),
                       reason: "Complete the privilege log first — producing before every privileged doc is annotated is the gap opposing counsel finds."),
               ]),
        ])

    /// Journalist — ICIJ-style verification with right-of-reply enforced.
    public static let storyBuild = WCWorkflowDefinition(
        defID: "builtin.journalist.story", name: "Story Build",
        persona: "Journalist",
        purpose: "Take a document set from ingest to a verified, publishable package — with right of reply enforced before publication.",
        operations: [
            op(1, "ingest", "Ingest & Verify Provenance",
               "Import the leak/FOIA set with its provenance note. Posts an Intake document.",
               posts: "IMP", launches: "sources", [
                f("dataset", "Dataset name", .text,
                  "What this set is and where it came from.",
                  placeholder: "Acme filings 2026", required: true),
                f("provenance", "Provenance", .longText,
                  "How you obtained it and why you trust it — the provenance note."),
               ]),
            op(2, "leads", "Find Leads",
               "Search and identify the threads worth pursuing.",
               launches: "search", [
                f("lead", "Lead description", .longText,
                  "The thread you're chasing and why it matters."),
               ]),
            op(3, "verify", "Verify Claims",
               "Every claim checked against evidence; conflicts preserved, not averaged.",
               launches: "findings", [
                f("claims", "Claims verified", .number,
                  "How many cited claims you verified this pass."),
                f("conflicts", "Open conflicts", .number,
                  "Contradictions still unresolved — they publish as conflicts, never guesses."),
               ]),
            op(4, "reply", "Right of Reply",
               "Record subjects contacted and their responses.",
               launches: "review", [
                f("subjectsContacted", "Subjects contacted", .number,
                  "Everyone named adversely who was offered a chance to respond."),
                f("replyRecorded", "Replies recorded", .bool,
                  "Turn on when every response (or non-response after fair deadline) is on the record."),
               ]),
            op(5, "publish", "Publication Package",
               "Assemble the verified, cited package. Posts a Publication document.",
               posts: "PUB", launches: "handoff", [
                f("headline", "Working title", .text,
                  "The story this package supports.", required: true),
               ], gates: [
                WCGate(rule: .fieldEquals(seq: 4, key: "replyRecorded", value: "Yes"),
                       reason: "Record right of reply first — publishing without offering a response is the gap that sinks the story."),
               ]),
        ])

    /// Researcher — protocol-led systematic review to an annotated edition.
    public static let systematicReview = WCWorkflowDefinition(
        defID: "builtin.researcher.review", name: "Systematic Review",
        persona: "Researcher / Historian",
        purpose: "From research protocol to annotated edition — screened, extracted, synthesized, and cited end to end.",
        operations: [
            op(1, "protocol", "Protocol",
               "Fix the research question and corpus before evidence is touched.",
               launches: "sources", [
                f("question", "Research question", .longText,
                  "The question this review answers — fixed before screening to prevent drift.",
                  required: true),
                f("criteria", "Inclusion criteria", .longText,
                  "What qualifies a source for this review."),
                f("window", "Records window", .dateRange,
                  "The period this review covers — sources outside it are out of scope."),
               ]),
            op(2, "screen", "Screen Corpus",
               "Screen sources in/out by the recorded criteria.",
               launches: "search", [
                f("included", "Sources included", .number, "Sources passing the criteria."),
                f("excluded", "Sources excluded", .number, "Sources screened out (reversible)."),
               ]),
            op(3, "extract", "Extract & Code",
               "Extract coded findings, each citing an evidence block.",
               launches: "findings", [
                f("findingsCount", "Findings extracted", .number,
                  "Coded findings recorded this pass."),
               ]),
            op(4, "synthesize", "Synthesize",
               "Compare accounts; both sides of every conflict preserved.",
               launches: "matrix", [
                f("synthesis", "Synthesis notes", .longText,
                  "The picture the evidence supports — and where accounts diverge."),
               ]),
            op(5, "edition", "Annotated Edition",
               "Assemble the edition with a sealed receipt. Posts an Edition document.",
               posts: "EDN", launches: "handoff", [
                f("editionTitle", "Edition title", .text, "The work this run produces.", required: true),
               ], gates: [
                WCGate(rule: .fieldPresent(seq: 1, key: "question"),
                       reason: "Fix the research question in Protocol first — an edition without a protocol is a scrapbook."),
               ]),
        ])

    /// Individual — the personal records lifecycle, in plain language.
    public static let lifeRecords = WCWorkflowDefinition(
        defID: "builtin.individual.records", name: "Life Records Checkup",
        persona: "Individual",
        purpose: "Gather your records, verify them, resolve what disagrees, and produce a safe pack to keep or share.",
        operations: [
            op(1, "gather", "Gather",
               "Point the app at the folders holding your records.",
               launches: "sources", [
                f("scope", "What this checkup covers", .text,
                  "The life area this run is about — property, insurance, identity, family.",
                  placeholder: "Insurance & property papers", required: true),
               ]),
            op(2, "verifyDocs", "Verify Documents",
               "Check the custody chain — originals hashed and intact.",
               launches: "audit", [
                f("verified", "Integrity verified", .bool,
                  "Turn on after Verify integrity passes on the Audit screen."),
               ]),
            op(3, "organize", "Organize & Label",
               "Confirm the people, dates, and documents were understood correctly.",
               launches: "knowledge", [
                f("corrections", "Corrections made", .number,
                  "Names/dates you fixed while reviewing."),
               ]),
            op(4, "resolve", "Resolve Conflicts",
               "Where records disagree, decide which is current — both kept on file.",
               launches: "timeline", [
                f("resolved", "Conflicts resolved", .number,
                  "Disagreements you settled (the record keeps both sides)."),
               ]),
            op(5, "pack", "Share / Archive Pack",
               "Produce a redacted pack to share, or a sealed archive to keep. Posts an Archive document.",
               posts: "ARC", launches: "handoff", [
                f("packName", "Pack name", .text, "What to call this pack.", required: true),
               ]),
        ])
}

// MARK: - Per-job workflows (explicit definitions)

/// CS1 (owner instructions 2026-12-10, Deep Engineering §1) — every launchable
/// persona job's guided workflow comes from its EXPLICIT definition
/// (WCJobDefinitions / WCJobDefinitionsData): stable operation IDs, typed input
/// keys, destination raw values, stable choice IDs, gates by operation ID,
/// completion evidence and a translation key per display string.
///
/// Before CS1 this factory matched documentation by the job's TITLE, split
/// workflow prose at semicolons, inferred field types from English words
/// ("date", "range"), chose a destination and a document type by English
/// keywords and fell back to a generic per-capability shell. A translated title
/// or choice could change the screen, the number of steps or close a gate. All
/// of that is gone: nothing here reads display text to decide structure. The
/// English behaviour at the baseline is the compatibility fixture
/// docs/owner-instructions-2026-12-10/data/wc-job-workflows-en-baseline-1db4bcef.json.
public nonisolated enum WCJobWorkflowFactory {

    /// Stable definition id, keyed by the launchable PersonaJob id
    /// (e.g. "job.inv.case-intake").
    public static func defID(forJobKey jobID: String) -> String { "job.\(jobID)" }

    /// The persona job id inside a job definition id ("job.inv.case-intake" -> "inv.case-intake").
    public static func jobID(forDefID defID: String) -> String? {
        defID.hasPrefix("job.") ? String(defID.dropFirst(4)) : nil
    }

    /// The job's workflow at its current revision, resolved from its explicit
    /// definition with the app's display text — or nil when the job has none
    /// (never a workflow guessed from the job's prose).
    public static func make(_ job: PersonaJob) -> WCWorkflowDefinition? {
        guard let spec = WCJobDefinitions.spec(forJobID: job.id) else {
            KalsmritikoshLog.workflow.error("Work Center: job \(job.id, privacy: .public) has no explicit definition; no workflow offered")
            return nil
        }
        return WCJobDefinitions.resolve(spec, revision: spec.currentRevision)
    }
}
