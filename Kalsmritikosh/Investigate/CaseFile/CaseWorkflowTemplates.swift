//
//  CaseWorkflowTemplates.swift
//  Kalsmritikosh
//
//  Case workflow (owner 2026-12-10: "we need each case inner workflow to be saved as well so user can later manipulate them").
//  The words and the pure parts of "the way a case is worked" and of the person's own templates:
//  • WorkflowTemplateBody — a way of working as STRUCTURE only: the plan's wording, question prompts, tasks with a role (never a
//    name) and the number of days after the case starts they are due, the automation policy, the map's layout choice and the
//    definitions of saved views (never card positions, hidden cards or search words), and the retention wording.
//  • WorkflowContentGuard — what keeps case content out of a template. Saving from a case strips people's names (the case's
//    people, who reported it, who is named), document names, the case title, email addresses, phone numbers, record identifiers,
//    quoted passages, amounts and dates, replacing each with a placeholder, and reports what was left out by kind and count
//    (never the words). Importing a file refuses one that carries any of them, or any field a template does not have.
//  • WorkflowTemplateDiff — what changed between two versions of a template, in plain lines.
//  • WorkflowTemplateFile — the export file: the template, its version and a SHA-256 checksum of its content.
//  Pure: nothing here reads or writes the ledger.
//

import Foundation
import CryptoKit

// MARK: - The parts of a way of working

/// Who does a task, as a role in the case (a template never names a person).
public nonisolated enum WorkflowRole: String, Codable, Sendable, CaseIterable, Identifiable {
    case owner, investigator, reviewer, contributor
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .owner: return "Case owner"
        case .investigator: return "Investigator"
        case .reviewer: return "Reviewer"
        case .contributor: return "Contributor"
        }
    }
}

/// One task of a way of working.
public nonisolated struct WorkflowTemplateTask: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var title: String
    public var type: ProfessionalTaskType
    public var priority: ProfessionalTaskPriority
    /// Days after the case starts it is due (nil: no due date).
    public var dueAfterDays: Int?
    /// Who does it (nil: whoever applies the template decides).
    public var role: WorkflowRole?
    public var id: String { title }
    public init(title: String, type: ProfessionalTaskType = .action, priority: ProfessionalTaskPriority = .normal, dueAfterDays: Int? = nil, role: WorkflowRole? = nil) {
        self.title = title; self.type = type; self.priority = priority; self.dueAfterDays = dueAfterDays; self.role = role
    }
}

/// The plan's wording.
public nonisolated struct WorkflowTemplatePlan: Codable, Sendable, Equatable, Hashable {
    public var method: String?
    public var evidenceToCollect: String?
    public var interviewsToHold: String?
    public var notes: String?
    public init(method: String? = nil, evidenceToCollect: String? = nil, interviewsToHold: String? = nil, notes: String? = nil) {
        self.method = method; self.evidenceToCollect = evidenceToCollect; self.interviewsToHold = interviewsToHold; self.notes = notes
    }
    public init(_ p: CasePlan) { self.init(method: p.method, evidenceToCollect: p.evidenceToCollect, interviewsToHold: p.interviewsToHold, notes: p.notes) }
    public var casePlan: CasePlan { CasePlan(method: method, evidenceToCollect: evidenceToCollect, interviewsToHold: interviewsToHold, notes: notes) }
    public var isEmpty: Bool { casePlan.isEmpty }
    /// (field label, its key path) in the plan's order.
    public static let fields: [(label: String, path: WritableKeyPath<WorkflowTemplatePlan, String?>)] = [
        ("Method", \.method), ("Evidence to collect", \.evidenceToCollect), ("Interviews", \.interviewsToHold), ("Notes", \.notes),
    ]
}

/// A saved view's definition: what it shows, never where cards are or which cards were hidden.
public nonisolated struct WorkflowTemplateView: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var name: String
    /// The view it starts from (CaseMapViewKind raw value).
    public var base: String
    /// The kinds of item shown (CaseMapNodeKind raw values; nil: the base view's own).
    public var kinds: [String]?
    public var awaitingOnly: Bool
    /// Groups collapsed (group ids such as "group:evidence"; nil: the base view's defaults).
    public var collapsed: [String]?
    public var id: String { name }
    public init(name: String, base: String, kinds: [String]? = nil, awaitingOnly: Bool = false, collapsed: [String]? = nil) {
        self.name = name; self.base = base; self.kinds = kinds; self.awaitingOnly = awaitingOnly; self.collapsed = collapsed
    }
    /// The filter a case's saved view gets from it (no search words, nothing hidden, folded or framed).
    public var filter: CaseMapFilter {
        CaseMapFilter(kinds: kinds.map { Set($0.compactMap(CaseMapNodeKind.init(rawValue:))) }, awaitingOnly: awaitingOnly, search: "", hidden: [], collapsed: collapsed)
    }
    public var baseKind: CaseMapViewKind { CaseMapViewKind(rawValue: base) ?? .overview }
}

/// The automation policy's settings that make sense in another case (budgets and the AI policy stay the standard ones).
public nonisolated struct WorkflowTemplateAutomation: Codable, Sendable, Equatable, Hashable {
    public var mode: CaseAutomationMode
    public var allowedTriggers: [String]
    public var allowedRecipes: [String]
    public var routeAutomatically: Bool
    public var requireIndependentReview: Bool
    public init(mode: CaseAutomationMode, allowedTriggers: [String], allowedRecipes: [String], routeAutomatically: Bool, requireIndependentReview: Bool) {
        self.mode = mode; self.allowedTriggers = allowedTriggers; self.allowedRecipes = allowedRecipes
        self.routeAutomatically = routeAutomatically; self.requireIndependentReview = requireIndependentReview
    }
    public init(_ p: CaseAutomationPolicy) {
        self.init(mode: p.mode, allowedTriggers: p.allowedTriggers.sorted(), allowedRecipes: p.allowedRecipes.sorted(), routeAutomatically: p.routeAutomatically,
                  requireIndependentReview: p.requireIndependentReview)
    }
    /// The policy it sets on a case (budgets and the AI policy as the case has them).
    public func applied(to base: CaseAutomationPolicy) -> CaseAutomationPolicy {
        var p = base
        p.mode = mode; p.allowedTriggers = allowedTriggers; p.allowedRecipes = allowedRecipes
        p.routeAutomatically = routeAutomatically; p.requireIndependentReview = requireIndependentReview
        return p
    }
    public var summary: String {
        let m: String
        switch mode { case .manual: m = "manual"; case .suggest: m = "suggestions"; case .execute: m = "configured execution" }
        return "Automation: \(m), \(allowedRecipes.count) rule\(allowedRecipes.count == 1 ? "" : "s") allowed" + (requireIndependentReview ? ", results reviewed by someone else" : "")
    }
}

/// A way of working as structure only.
public nonisolated struct WorkflowTemplateBody: Codable, Sendable, Equatable, Hashable {
    public static let formatVersion = 1
    public var plan: WorkflowTemplatePlan
    /// Question or allegation prompts (wording with placeholders, never a case's own words with names in them).
    public var questions: [String]
    /// The tasks in the order they are worked.
    public var tasks: [WorkflowTemplateTask]
    public var automation: WorkflowTemplateAutomation?
    /// The map's Story layout (CaseMapStoryLayout.Kind raw value; nil: the profession's own).
    public var storyLayout: String?
    public var views: [WorkflowTemplateView]
    public var retentionPolicy: String?
    public init(plan: WorkflowTemplatePlan = .init(), questions: [String] = [], tasks: [WorkflowTemplateTask] = [], automation: WorkflowTemplateAutomation? = nil,
                storyLayout: String? = nil, views: [WorkflowTemplateView] = [], retentionPolicy: String? = nil) {
        self.plan = plan; self.questions = questions; self.tasks = tasks; self.automation = automation; self.storyLayout = storyLayout
        self.views = views; self.retentionPolicy = retentionPolicy
    }

    /// A built-in template's parts (its tasks' "due in N days" are days after the case starts; no roles).
    public init(builtIn t: CaseTemplate) {
        self.init(plan: WorkflowTemplatePlan(t.plan), questions: t.allegationPrompts,
                  tasks: t.tasks.map { WorkflowTemplateTask(title: $0.title, type: $0.type, priority: $0.priority, dueAfterDays: $0.dueInDays, role: nil) },
                  retentionPolicy: t.retentionPolicy)
    }

    /// Every text a person wrote into the template (for the content check), with where it is.
    public var texts: [(place: String, text: String)] {
        var out: [(String, String)] = []
        for f in WorkflowTemplatePlan.fields { if let v = plan[keyPath: f.path] { out.append(("plan: \(f.label.lowercased())", v)) } }
        for q in questions { out.append(("question", q)) }
        for t in tasks { out.append(("task", t.title)) }
        for v in views { out.append(("saved view", v.name)) }
        if let r = retentionPolicy { out.append(("retention", r)) }
        return out
    }

    /// The canonical JSON (sorted keys), which the checksum and the stored digest are computed from.
    public func canonicalJSON() throws -> String {
        let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys]
        return String(decoding: try enc.encode(self), as: UTF8.self)
    }
    public static func decode(_ json: String) throws -> WorkflowTemplateBody {
        try JSONDecoder().decode(WorkflowTemplateBody.self, from: Data(json.utf8))
    }

    /// "4 tasks, 2 questions, a plan, automation, 1 saved view".
    public var summary: String {
        var parts: [String] = []
        parts.append("\(tasks.count) task\(tasks.count == 1 ? "" : "s")")
        parts.append("\(questions.count) question\(questions.count == 1 ? "" : "s")")
        if !plan.isEmpty { parts.append("a plan") }
        if automation != nil { parts.append("automation settings") }
        if storyLayout != nil { parts.append("a map layout") }
        if !views.isEmpty { parts.append("\(views.count) saved view\(views.count == 1 ? "" : "s")") }
        return parts.joined(separator: ", ")
    }
}

// MARK: - Versions, states and uses

/// Where a template version came from.
public nonisolated enum WorkflowTemplateOrigin: String, Codable, Sendable, CaseIterable {
    case new, fromCase, edited, duplicated, imported
    public var label: String {
        switch self {
        case .new: return "made by hand"
        case .fromCase: return "saved from a case"
        case .edited: return "edited"
        case .duplicated: return "a copy of another template"
        case .imported: return "imported from a file"
        }
    }
}

/// What a save, an import or a use left out (by kind and count; never the words themselves).
public nonisolated struct WorkflowLeftOut: Codable, Sendable, Equatable, Hashable {
    public var kind: String
    public var count: Int
    public init(kind: String, count: Int) { self.kind = kind; self.count = count }
    public static func merged(_ items: [WorkflowLeftOut]) -> [WorkflowLeftOut] {
        var order: [String] = []
        var counts: [String: Int] = [:]
        for i in items where i.count > 0 {
            if counts[i.kind] == nil { order.append(i.kind) }
            counts[i.kind, default: 0] += i.count
        }
        return order.map { WorkflowLeftOut(kind: $0, count: counts[$0] ?? 0) }
    }
    /// "Left out of the template: people's names (3), document names (1)." (nil when nothing was left out).
    public static func sentence(_ items: [WorkflowLeftOut]) -> String? {
        let m = merged(items)
        guard !m.isEmpty else { return nil }
        return "Left out of the template: " + m.map { "\($0.kind) (\($0.count))" }.joined(separator: ", ") + "."
    }
}

/// One stored version of a person's template.
public nonisolated struct WorkflowTemplateVersion: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let templateID: UUID
    public let version: Int
    public let name: String
    public let description: String?
    public let profession: String?
    public let subject: String?
    public let body: WorkflowTemplateBody
    public let bodySHA256: String
    public let origin: WorkflowTemplateOrigin
    public let parentID: UUID?
    public let leftOut: [WorkflowLeftOut]
    public let createdBy: String
    public let createdAt: Date
}

/// A template with all its versions and whether it is withdrawn.
public nonisolated struct WorkflowTemplateSummary: Identifiable, Sendable, Equatable {
    public let templateID: UUID
    public let versions: [WorkflowTemplateVersion]
    public let withdrawn: Bool
    /// When and why it was withdrawn or brought back (newest first).
    public let states: [(action: String, reason: String?, by: String, at: Date)]
    public var id: UUID { templateID }
    public var latest: WorkflowTemplateVersion? { versions.last }
    public static func == (a: WorkflowTemplateSummary, b: WorkflowTemplateSummary) -> Bool {
        a.templateID == b.templateID && a.versions == b.versions && a.withdrawn == b.withdrawn && a.states.count == b.states.count
    }
}

/// A template a case can use: one of the app's own, or one of the person's (a chosen version).
public nonisolated enum WorkflowTemplateChoice: Sendable, Equatable, Hashable, Identifiable {
    case builtIn(String)
    case user(versionID: UUID)
    public var id: String {
        switch self {
        case .builtIn(let id): return "builtin:\(id)"
        case .user(let v): return "user:\(v.uuidString)"
        }
    }
    public init?(id: String) {
        if id.hasPrefix("builtin:") { self = .builtIn(String(id.dropFirst(8))); return }
        if id.hasPrefix("user:"), let v = UUID(uuidString: String(id.dropFirst(5))) { self = .user(versionID: v); return }
        if CaseTemplate.template(id: id) != nil { self = .builtIn(id); return }
        return nil
    }
}

/// What applying a template did to a case: what it added and what it left as it was (never overwritten, never doubled).
public nonisolated struct WorkflowApplyReport: Codable, Sendable, Equatable {
    public var added: [String] = []
    public var skipped: [String] = []
    /// The map layout the case should use (a preference kept on this Mac, set by the screen; nil: none to set).
    public var storyLayoutToSet: String? = nil
    public init() {}
    public var sentence: String {
        var s = added.isEmpty ? "Nothing was added; the case already had every part." : "Added: " + added.joined(separator: "; ") + "."
        if !skipped.isEmpty { s += " Left as it was: " + skipped.joined(separator: "; ") + "." }
        return s
    }
}

/// One recorded use of a template by a case.
public nonisolated struct CaseWorkflowTemplateUse: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let caseID: UUID
    public let templateID: String
    public let templateVersion: Int
    public let versionID: UUID?
    public let templateName: String
    public let mode: String
    public let startDate: Date?
    public let report: WorkflowApplyReport
    public let appliedBy: String
    public let appliedAt: Date
    public var isBuiltIn: Bool { templateID.hasPrefix("builtin:") }
    public var line: String {
        "\(templateName)" + (isBuiltIn ? " (built in)" : " (version \(templateVersion))") + " — "
            + (mode == "newCase" ? "used to start the case" : "applied") + " by \(appliedBy) on \(appliedAt.formatted(date: .abbreviated, time: .omitted))"
    }
}

// MARK: - Task history

/// One change in a task's own history: its status, its due date (set, moved or proposed), who does it, or its title.
public nonisolated struct CaseTaskHistoryEntry: Identifiable, Sendable, Equatable {
    public enum Kind: String, Sendable { case created, status, due, dueProposed, assignee, renamed, other }
    public let id: String
    public let kind: Kind
    public let before: String?
    public let after: String?
    public let by: String
    public let at: Date
    public let reason: String?
    public var line: String {
        switch kind {
        case .created: return "Added" + (after.map { " (\($0))" } ?? "")
        case .status: return "Status: \(before ?? "—") → \(after ?? "—")"
        case .due: return "Due: \(before ?? "none") → \(after ?? "none")"
        case .dueProposed: return "Due date proposed: \(after ?? "—") (not confirmed)"
        case .assignee: return "Who does it: \(before ?? "nobody") → \(after ?? "nobody")"
        case .renamed: return "Renamed" + (reason.map { ": \($0)" } ?? "")
        case .other: return reason ?? "Changed"
        }
    }
}

/// A task as the way of working shows it: the task, its due date (confirmed, else proposed) and its own history.
public nonisolated struct CaseWorkflowTask: Identifiable, Sendable, Equatable {
    public let task: ProfessionalTask
    public let due: Deadline?
    public let proposedDue: DeadlineCandidate?
    public let history: [CaseTaskHistoryEntry]
    public var id: UUID { task.id }
    public var isWithdrawn: Bool { [.cancelled, .superseded].contains(task.status) }
    public var dueDate: Date? { due?.value.date ?? proposedDue?.value.date }
}

/// The way a case is worked, gathered from what is stored.
public nonisolated struct CaseWorkflow: Sendable {
    public let caseID: UUID
    public let openedAt: Date
    public let profile: CaseProfile
    public let questions: [CaseAllegation]
    public let tasks: [CaseWorkflowTask]
    public let automation: CaseAutomationPolicyVersion?
    public let views: [CaseMapSavedView]
    public let uses: [CaseWorkflowTemplateUse]
    /// Whether the person set the tasks' order (else: by due date, then when added).
    public let orderSet: Bool
    public var plan: CasePlan { profile.plan }
    /// The built-in template the case was set up with (profile kind), if any.
    public var builtIn: CaseTemplate? { CaseTemplate.template(id: profile.kind) }
}

// MARK: - Keeping case content out

public nonisolated enum WorkflowContentGuard {

    /// The words of one case that must never reach a template.
    public struct Terms: Sendable, Equatable {
        /// The case's own people (and who works on it): whole names, and each surname or first name on its own.
        public var names: [String] = []
        /// People named anywhere else in this library: whole names of two words or more.
        public var otherNames: [String] = []
        public var documents: [String] = []
        public var caseTitle: String?
        /// Reference numbers, places and other words of the case (matched whole).
        public var other: [String] = []
        /// Names the app read in the case's documents (people, firms, places): whole, case-insensitively when two words or more.
        public var documentWords: [String] = []
        public init(names: [String] = [], otherNames: [String] = [], documents: [String] = [], caseTitle: String? = nil, other: [String] = [],
                    documentWords: [String] = []) {
            self.names = names; self.otherNames = otherNames; self.documents = documents; self.caseTitle = caseTitle; self.other = other
            self.documentWords = documentWords
        }
    }

    static func regex(_ p: String) -> NSRegularExpression? { try? NSRegularExpression(pattern: p, options: [.caseInsensitive]) }
    static let email = regex(#"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#)
    static let phone = regex(#"(?<![\w\d])\+?\d[\d ()\-]{7,}\d(?![\w\d])"#)
    static let uuid = regex(#"\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b"#)
    static let fileName = regex(#"\b[\w\-]+\.(pdf|docx?|xlsx?|pptx?|eml|msg|txt|rtf|csv|jpe?g|png|heic|tiff?|zip|mbox|mp3|m4a|wav|mov|mp4)\b"#)
    /// A quoted passage of three words or more.
    static let quote = regex(#"[“"«]([^”"»]*\s[^”"»]*\s[^”"»]*)[”"»]"#)
    static let amount = regex(#"(?:[$£€₹¥]\s?\d[\d,]*(?:\.\d+)?|\b(?:USD|GBP|EUR|INR|JPY|Rs\.?)\s?\d[\d,]*(?:\.\d+)?|\b\d[\d,]*(?:\.\d+)?\s?(?:USD|GBP|EUR|INR|JPY|rupees|dollars|pounds|euros)\b)"#)
    /// A reference such as INV-2041 or CL/7781 (letters then digits).
    static let reference = try? NSRegularExpression(pattern: #"\b[A-Z]{2,}[-/]?\d{2,}[\w\-/]*"#)
    /// A number of four digits or more (an account, a claim, a phone extension).
    static let longNumber = regex(#"(?<![\w\[])\d[\d,]{3,}(?![\w\]])"#)
    /// Two or more capitalised words in a row — a person's, a firm's or a place's name — inside a sentence.
    static let properNoun = try? NSRegularExpression(pattern: #"\p{Lu}[\p{Ll}\p{Lu}'’\-]+(?:\s+\p{Lu}[\p{Ll}\p{Lu}'’\-]+)+"#)
    static let date = regex(#"\b(?:\d{1,2}[/.\-]\d{1,2}[/.\-]\d{2,4}|\d{4}-\d{2}-\d{2}|\d{1,2}(?:st|nd|rd|th)?\s+(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec)[a-z]*\.?\s+\d{4}|(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec)[a-z]*\.?\s+\d{1,2},?\s+\d{4})\b"#)

    /// A name is matched as whole words (case-insensitively unless `exactCase`); very short names (under 3 letters) are not.
    static func nameRegex(_ name: String, exactCase: Bool = false) -> NSRegularExpression? {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count >= 3 else { return nil }
        return try? NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])"# + NSRegularExpression.escapedPattern(for: clean) + #"(?![\p{L}\p{N}])"#,
                                        options: exactCase ? [] : [.caseInsensitive])
    }

    /// The parts of a person's name worth matching on their own (a surname or a first name of three letters or more, written
    /// with a capital — matched with its capital, so "grant applications" is not taken for Mr Grant).
    static func nameParts(_ name: String) -> [String] {
        let whole = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = whole.split(whereSeparator: { $0.isWhitespace || $0 == "," }).map(String.init)
            .filter { $0.count >= 3 && $0.first?.isUppercase == true && !$0.hasSuffix(".") }
        return parts.count > 1 ? parts : []
    }

    /// Replace a word list (longest first; a quick look before each pattern).
    static func replaceAll(_ words: [String], exactCase: Bool, in text: inout String, with placeholder: String) -> Int {
        var n = 0
        for w in Set(words.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }).filter({ $0.count >= 3 }).sorted(by: { $0.count > $1.count }) {
            let found = exactCase ? text.contains(w) : text.lowercased().contains(w.lowercased())
            guard found else { continue }
            n += replace(nameRegex(w, exactCase: exactCase), in: &text, with: placeholder)
        }
        return n
    }

    static func replace(_ re: NSRegularExpression?, in text: inout String, with placeholder: String) -> Int {
        guard let re else { return 0 }
        let ns = text as NSString
        let n = re.numberOfMatches(in: text, range: NSRange(location: 0, length: ns.length))
        guard n > 0 else { return 0 }
        text = re.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: ns.length), withTemplate: NSRegularExpression.escapedTemplate(for: placeholder))
        return n
    }

    /// Strip one text of case content: each item replaced by a placeholder, and what was left out (kind and count).
    /// `properNouns`: also replace two or more capitalised words in a row inside a sentence (for a question or a task, which
    /// name the case's own people, firms and places; not for plan wording, which names methods such as "Proof Standard").
    public static func strip(_ text: String, terms: Terms, properNouns: Bool = false) -> (text: String, leftOut: [WorkflowLeftOut]) {
        var t = text
        var out: [WorkflowLeftOut] = []
        func note(_ kind: String, _ n: Int) { if n > 0 { out.append(WorkflowLeftOut(kind: kind, count: n)) } }
        note("quoted passages", replace(quote, in: &t, with: "[quote]"))
        note("email addresses", replace(email, in: &t, with: "[email]"))
        note("record identifiers", replace(uuid, in: &t, with: "[record]"))
        note("document names", replaceAll(terms.documents, exactCase: false, in: &t, with: "[document]"))
        note("document names", replace(fileName, in: &t, with: "[document]"))
        if let title = terms.caseTitle, title.split(separator: " ").count >= 2 {
            note("the case title", replaceAll([title], exactCase: false, in: &t, with: "[case]"))
        }
        note("reference numbers and places", replaceAll(terms.other, exactCase: false, in: &t, with: "[reference]"))
        // Whole names first (longest first, so "Asha Rao" goes before "Asha"), then each part of a case person's name.
        // A one-word name ("Will", "Grace") is matched with its capital only, so ordinary words stay.
        func words(_ s: String) -> Int { s.split(whereSeparator: { $0.isWhitespace }).count }
        let whole = (terms.names + terms.otherNames).filter { words($0) >= 2 }
        note("people's names", replaceAll(whole, exactCase: false, in: &t, with: "[person]"))
        note("people's names", replaceAll(terms.names.filter { words($0) == 1 } + terms.names.flatMap(nameParts), exactCase: true, in: &t, with: "[person]"))
        note("names read in the case's documents", replaceAll(terms.documentWords.filter { words($0) >= 2 }, exactCase: false, in: &t, with: "[name]"))
        note("names read in the case's documents", replaceAll(terms.documentWords.filter { words($0) == 1 && $0.first?.isUppercase == true }, exactCase: true, in: &t, with: "[name]"))
        note("amounts", replace(amount, in: &t, with: "[amount]"))
        note("dates", replace(date, in: &t, with: "[date]"))
        note("phone numbers", replace(phone, in: &t, with: "[phone]"))
        note("reference numbers and places", replace(reference, in: &t, with: "[reference]"))
        note("numbers", replace(longNumber, in: &t, with: "[number]"))
        if properNouns, let re = properNoun {
            // A run at the very start is the sentence's first word and what follows it; it is left (it may be "Second-person review").
            let ns = t as NSString
            let runs = re.matches(in: t, range: NSRange(location: 0, length: ns.length)).filter { $0.range.location > 0 }
            for m in runs.reversed() { t = (t as NSString).replacingCharacters(in: m.range, with: "[name]") }
            note("names of people, firms or places", runs.count)
        }
        return (t.trimmingCharacters(in: .whitespacesAndNewlines), WorkflowLeftOut.merged(out))
    }

    /// What in a text is case content a template may not carry (for an import or a hand edit): kinds found, never the words.
    /// `names`: the people's names known in this library (every case's people and the people named in documents).
    public static func contentFound(_ text: String, names: [String]) -> [String] {
        var kinds: [String] = []
        let ns = text as NSString
        let all = NSRange(location: 0, length: ns.length)
        func has(_ re: NSRegularExpression?) -> Bool { re?.firstMatch(in: text, range: all) != nil }
        if has(email) { kinds.append("an email address") }
        if has(uuid) { kinds.append("a record identifier") }
        if has(fileName) { kinds.append("a document name") }
        if has(quote) { kinds.append("a quoted passage") }
        if has(phone) { kinds.append("a phone number") }
        let lower = text.lowercased()
        // Whole names of two words or more (a one-word name would match ordinary words).
        for n in names where n.split(whereSeparator: { $0.isWhitespace }).count >= 2 && lower.contains(n.lowercased()) {
            if has(nameRegex(n)) { kinds.append("a person's name"); break }
        }
        return kinds
    }
}

// MARK: - Comparing two versions

public nonisolated enum WorkflowTemplateDiff {
    /// What changed from `a` to `b`, one plain line each (empty: nothing changed).
    public static func lines(from a: WorkflowTemplateBody, to b: WorkflowTemplateBody) -> [String] {
        var out: [String] = []
        for f in WorkflowTemplatePlan.fields where a.plan[keyPath: f.path] != b.plan[keyPath: f.path] {
            let was = a.plan[keyPath: f.path] ?? "", now = b.plan[keyPath: f.path] ?? ""
            out.append(was.isEmpty ? "Plan — \(f.label.lowercased()) added" : now.isEmpty ? "Plan — \(f.label.lowercased()) removed" : "Plan — \(f.label.lowercased()) changed")
        }
        let qa = Set(a.questions), qb = Set(b.questions)
        for q in b.questions where !qa.contains(q) { out.append("Question added: \(q)") }
        for q in a.questions where !qb.contains(q) { out.append("Question removed: \(q)") }
        let ta = Dictionary(a.tasks.map { ($0.title, $0) }, uniquingKeysWith: { x, _ in x })
        let tb = Dictionary(b.tasks.map { ($0.title, $0) }, uniquingKeysWith: { x, _ in x })
        for t in b.tasks where ta[t.title] == nil { out.append("Task added: \(t.title)" + (t.dueAfterDays.map { " (day \($0))" } ?? "")) }
        for t in a.tasks where tb[t.title] == nil { out.append("Task removed: \(t.title)") }
        for t in b.tasks {
            guard let old = ta[t.title], old != t else { continue }
            var what: [String] = []
            if old.dueAfterDays != t.dueAfterDays { what.append("due \(old.dueAfterDays.map { "day \($0)" } ?? "none") → \(t.dueAfterDays.map { "day \($0)" } ?? "none")") }
            if old.role != t.role { what.append("who \(old.role?.label ?? "not set") → \(t.role?.label ?? "not set")") }
            if old.priority != t.priority { what.append("priority \(old.priority.rawValue) → \(t.priority.rawValue)") }
            if old.type != t.type { what.append("kind \(old.type.rawValue) → \(t.type.rawValue)") }
            out.append("Task changed: \(t.title) — " + what.joined(separator: ", "))
        }
        let common = b.tasks.map(\.title).filter { ta[$0] != nil }
        let commonBefore = a.tasks.map(\.title).filter { tb[$0] != nil }
        if common != commonBefore { out.append("Tasks put in a different order") }
        if a.automation != b.automation { out.append("Automation: \(a.automation?.summary ?? "not set") → \(b.automation?.summary ?? "not set")") }
        if a.storyLayout != b.storyLayout {
            func name(_ s: String?) -> String { s.flatMap(CaseMapStoryLayout.Kind.init(rawValue:))?.title ?? "the profession's own" }
            out.append("Map layout: \(name(a.storyLayout)) → \(name(b.storyLayout))")
        }
        let va = Dictionary(a.views.map { ($0.name, $0) }, uniquingKeysWith: { x, _ in x }), vb = Dictionary(b.views.map { ($0.name, $0) }, uniquingKeysWith: { x, _ in x })
        for v in b.views where va[v.name] == nil { out.append("Saved view added: \(v.name)") }
        for v in a.views where vb[v.name] == nil { out.append("Saved view removed: \(v.name)") }
        for v in b.views { if let old = va[v.name], old != v { out.append("Saved view changed: \(v.name)") } }
        if a.retentionPolicy != b.retentionPolicy { out.append("Retention changed") }
        return out
    }
}

// MARK: - The export file

public nonisolated struct WorkflowTemplateFile: Codable, Sendable, Equatable {
    public static let format = "ime-workflow-template"
    /// The fields a file may have (an unknown one is refused: a template carries nothing else).
    static let fileKeys: Set<String> = ["format", "formatVersion", "name", "description", "profession", "subject", "templateVersion", "body", "sha256", "exportedAt"]
    static let bodyKeys: Set<String> = ["plan", "questions", "tasks", "automation", "storyLayout", "views", "retentionPolicy"]

    public var format: String
    public var formatVersion: Int
    public var name: String
    public var description: String?
    public var profession: String?
    public var subject: String?
    public var templateVersion: Int
    public var body: WorkflowTemplateBody
    /// SHA-256 of the content's canonical JSON (name, description, profession, subject, templateVersion, body).
    public var sha256: String
    public var exportedAt: String?

    struct Content: Codable { let name: String; let description: String?; let profession: String?; let subject: String?; let templateVersion: Int; let body: WorkflowTemplateBody }

    static func checksum(name: String, description: String?, profession: String?, subject: String?, templateVersion: Int, body: WorkflowTemplateBody) throws -> String {
        let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys]
        let data = try enc.encode(Content(name: name, description: description, profession: profession, subject: subject, templateVersion: templateVersion, body: body))
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    public init(_ v: WorkflowTemplateVersion, exportedAt: Date = Date()) throws {
        format = Self.format; formatVersion = WorkflowTemplateBody.formatVersion
        name = v.name; description = v.description; profession = v.profession; subject = v.subject; templateVersion = v.version; body = v.body
        sha256 = try Self.checksum(name: v.name, description: v.description, profession: v.profession, subject: v.subject, templateVersion: v.version, body: v.body)
        self.exportedAt = ISO8601DateFormatter().string(from: exportedAt)
    }

    public func encoded() throws -> Data {
        let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys, .prettyPrinted]
        return try enc.encode(self)
    }

    public enum ImportError: Error, Equatable, LocalizedError {
        case notATemplate(String)
        case checksum
        case caseContent([String])
        public var errorDescription: String? {
            switch self {
            case .notATemplate(let why): return "This file is not a template the app can read: \(why)."
            case .checksum: return "This file was changed after it was exported (its checksum does not match), so it was not imported."
            case .caseContent(let kinds): return "This file carries case content (\(kinds.joined(separator: ", "))). A template holds only the way of working, so it was not imported."
            }
        }
    }

    /// Read and check a file: its format, every field (nothing a template does not have), its checksum and its content.
    public static func read(_ data: Data, knownNames: [String]) throws -> WorkflowTemplateFile {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ImportError.notATemplate("it is not a JSON object") }
        let extra = Set(obj.keys).subtracting(fileKeys)
        if !extra.isEmpty { throw ImportError.caseContent(extra.sorted().map { "a field “\($0)”" }) }
        if let body = obj["body"] as? [String: Any] {
            let extraBody = Set(body.keys).subtracting(bodyKeys)
            if !extraBody.isEmpty { throw ImportError.caseContent(extraBody.sorted().map { "a field “\($0)”" }) }
        }
        let file: WorkflowTemplateFile
        do { file = try JSONDecoder().decode(WorkflowTemplateFile.self, from: data) } catch {
            throw ImportError.notATemplate(error.localizedDescription)
        }
        guard file.format == format else { throw ImportError.notATemplate("its format is “\(file.format)”") }
        guard file.formatVersion <= WorkflowTemplateBody.formatVersion else { throw ImportError.notATemplate("it was made by a newer version of the app (format \(file.formatVersion))") }
        guard try checksum(name: file.name, description: file.description, profession: file.profession, subject: file.subject,
                           templateVersion: file.templateVersion, body: file.body) == file.sha256 else { throw ImportError.checksum }
        var texts = file.body.texts.map(\.text) + [file.name]
        if let d = file.description { texts.append(d) }
        let found = Array(Set(texts.flatMap { WorkflowContentGuard.contentFound($0, names: knownNames) })).sorted()
        if !found.isEmpty { throw ImportError.caseContent(found) }
        return file
    }
}
