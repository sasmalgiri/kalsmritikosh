//
//  HelpRegistry.swift
//  Kalsmritikosh
//
//  ONE help registry (App Store completion instructions §6.12): every piece of guidance the app shows —
//  the Get started guide, the searchable offline help, the nine persona recipes, the screen guides, the
//  evidence vocabulary, the safety explanations, the subscription help and troubleshooting — is a
//  `HelpTopic` defined here, with a stable id. The Guide screen renders and searches this list; the
//  Help menu, the ⓘ information buttons (`InfoPopoverButton(topic:)`), the tutorial and the generated
//  `docs/USER_MANUAL.md` / `docs/HELP_COVERAGE_MATRIX.md` all read the same definitions, so a wording
//  fixed here is fixed everywhere and nothing drifts.
//
//  Every control name quoted in a topic (`controls`) must exist as a literal in the UI sources —
//  `HelpRegistryTests` scans for it — so help never names a button that is not there. Persona recipes
//  are derived from the real job catalogue and job documentation rather than written by hand.
//
//  Wording rules (§6.10): quotations are checked, but a source can be wrong; shared text is not
//  independent corroboration; a repeated amount proves neither agreement nor fraud; a confidence figure
//  is not calibrated until it has been validated; the app documents and finds, the person decides.
//

import Foundation

/// What kind of help a topic is; the Guide groups by this.
public nonisolated enum HelpKind: String, CaseIterable, Sendable {
    case getStarted, task, persona, screen, concept, safety, subscription, troubleshooting

    public var title: String {
        switch self {
        case .getStarted: return "Get started"
        case .task: return "How do I…"
        case .persona: return "By profession"
        case .screen: return "The screens"
        case .concept: return "Words the app uses"
        case .safety: return "Reading results carefully"
        case .subscription: return "Subscription and access"
        case .troubleshooting: return "When something goes wrong"
        }
    }

    public var symbol: String {
        switch self {
        case .getStarted: return "flag.checkered"
        case .task: return "list.bullet.rectangle"
        case .persona: return "person.2"
        case .screen: return "square.grid.2x2"
        case .concept: return "character.book.closed"
        case .safety: return "exclamationmark.shield"
        case .subscription: return "creditcard"
        case .troubleshooting: return "wrench.and.screwdriver"
        }
    }
}

/// One help topic. `id` is stable (used by Help links, ⓘ buttons and the coverage matrix); `controls`
/// are the exact button/menu names the topic tells the person to use.
public nonisolated struct HelpTopic: Identifiable, Sendable, Equatable {
    public let id: String
    public let kind: HelpKind
    public let title: String
    /// One or two sentences: what this is for.
    public let summary: String
    /// Numbered steps, in order (empty for concepts).
    public var steps: [String] = []
    /// Further paragraphs under the steps.
    public var notes: [String] = []
    /// Exact names of the controls the topic refers to (verified against the UI sources).
    public var controls: [String] = []
    /// The screen to open for this topic, when one applies.
    public var destination: Destination? = nil
    /// Extra search words beyond the title and text.
    public var keywords: [String] = []
    /// Persona recipes: the profession this is for (the persona application label).
    public var persona: String? = nil

    /// Everything searchable, lowercased.
    var searchText: String {
        ([title, summary] + steps + notes + controls + keywords + [persona ?? ""]).joined(separator: " ").lowercased()
    }
}

public nonisolated enum HelpRegistry {

    // MARK: - Lookup and search

    public static func topic(_ id: String) -> HelpTopic? { byID[id] }

    public static func topics(of kind: HelpKind) -> [HelpTopic] { all.filter { $0.kind == kind } }

    /// Task search: every word typed must appear somewhere in the topic; titles rank first.
    public static func search(_ query: String) -> [HelpTopic] {
        let words = query.lowercased().split(whereSeparator: { $0.isWhitespace || $0 == "," }).map(String.init)
        guard !words.isEmpty else { return all }
        return all.filter { t in
            let text = t.searchText
            return words.allSatisfy { text.contains($0) }
        }.sorted { a, b in
            let at = words.allSatisfy { a.title.lowercased().contains($0) }
            let bt = words.allSatisfy { b.title.lowercased().contains($0) }
            if at != bt { return at }
            return a.kind.rawValue < b.kind.rawValue
        }
    }

    /// The screen topic for a destination (every sidebar destination has one).
    public static func screenTopic(for destination: Destination) -> HelpTopic? {
        all.first { $0.kind == .screen && $0.destination == destination }
    }

    public static let all: [HelpTopic] =
        [getStarted] + tasks + personaRecipes + screens + concepts + caseMapContext + safety + subscription + troubleshooting

    /// CS3 (owner 2026-12-10): the interface language and its limits. Owner 2026-12-22: English only in this release — the
    /// eleven-language topic returns with `InterfaceLanguage.otherLanguagesOn` (a separate value: one literal per branch
    /// keeps the type checker fast).
    static let interfaceLanguageTopic: HelpTopic = InterfaceLanguage.otherLanguagesOn ? interfaceLanguageTopicOn : interfaceLanguageTopicOff

    private static let interfaceLanguageTopicOn = HelpTopic(
            id: "task-interface-language", kind: .task, title: "The app's language: choose it, and what it does and does not change",
            summary: "The app's menus, buttons, messages and help can be shown in English, Deutsch, Español, Français, हिन्दी, Italiano, 日本語, 한국어, Português (Brasil), 简体中文 or 繁體中文 — or in the same language as this Mac. The language is yours, not a case's: it never changes a case's country, its procedure, its evidence or a document already issued, and names, case numbers and quotations from your documents are never translated.",
            steps: [
                "On the first screen, or later in Settings ▸ Your work, choose a language under “Language”. Each language is listed by its own name. “Same as this Mac” follows the language order set in the Mac's System Settings.",
                "The new language is used when the app starts again: press “Relaunch now”, or keep working and it applies the next time you open the app. Your cases and documents stay exactly as they are; every change you made is already saved.",
                "In the ⌘K palette you can type a screen's name in your language or in English, and the official acronyms (SIU, CNR, PDF…) work in every language.",
                "Your default working country (Settings ▸ Your work ▸ “Where you mostly work”) and each case's professional context are separate from the language: a person in India working in French on an England-and-Wales matter sees French controls and the matter's own procedure."
            ],
            notes: ["Translations other than English are machine drafts that no native professional has reviewed; where a translation and the English differ, the English governs. The screens, messages, guided workflows and Help are translated; a few rarely used texts may still show in English, and the body of a general case-file report is written in English (see “Issuing a report”).",
                    "A report's own language is chosen when it is issued (see “Issuing a report”), separately from the app's language; a report already issued is never rewritten.",
                    "The language of the app is separate from what the app can read: searching, reading scanned pages, transcribing recordings and AI each support their own languages (see docs/localization/LANGUAGE_SUPPORT.md). Known limits of this Mac's readers: Hindi speech is written in Latin letters; Arabic speech is transcribed only on a Mac that has an Arabic recogniser (otherwise the transcript is flagged as not in the case's language); a Bengali or Tamil PDF whose own text is broken is flagged for a person but not re-read from the page picture (the Mac reads Devanagari pictures, not Bengali or Tamil); and the Mac cannot tell handwriting from print, so a scanned or photographed page waits for a person's check unless Online judged it printed."],
            controls: ["Language", "Relaunch now"],
            destination: .settings,
            keywords: ["language", "translation", "interface language", "display language", "german", "spanish", "french", "hindi", "italian",
                       "japanese", "korean", "portuguese", "chinese", "relaunch", "same as this mac", "locale"])

    private static let interfaceLanguageTopicOff = HelpTopic(
            id: "task-interface-language", kind: .task, title: "The app's language: English in this release, and what the app can read",
            summary: "In this release the app is shown in English only — on the Mac, the iPhone and the iPad, whatever the device's language. The other ten languages (Deutsch, Español, Français, हिन्दी, Italiano, 日本語, 한국어, Português (Brasil), 简体中文, 繁體中文) are kept for a later release. Documents in any language are still kept, searched and read, and names, case numbers and quotations from your documents are never translated.",
            steps: [
                "Nothing to set: the app starts in English. Your cases and documents are the same in every language.",
                "A report's own words (headings, labels, page numbers) are in English in this release; quotations, names and case numbers stay as written in your documents.",
                "Your default working country (Settings ▸ Your work ▸ “Where you mostly work”) and each case's professional context are separate from the language: a case in India, Germany or Japan reads its scans and recordings in that country's language first."
            ],
            notes: ["The language of the app is separate from what the app can read: searching, reading scanned pages, transcribing recordings and AI each support their own languages (see docs/localization/LANGUAGE_SUPPORT.md). Known limits of this Mac's readers: Hindi speech is written in Latin letters; Arabic speech is transcribed only on a Mac that has an Arabic recogniser (otherwise the transcript is flagged as not in the case's language); a Bengali or Tamil PDF whose own text is broken is flagged for a person but not re-read from the page picture (the Mac reads Devanagari pictures, not Bengali or Tamil); and the Mac cannot tell handwriting from print, so a scanned or photographed page waits for a person's check unless Online judged it printed."],
            controls: [],
            destination: .settings,
            keywords: ["language", "english", "translation", "interface language", "display language", "hindi", "arabic", "bengali", "tamil",
                       "handwriting", "speech", "locale"])

    private static let byID: [String: HelpTopic] = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

    // MARK: - Get started

    /// §6.5 — the short offline Get started guide, with the exact current control names.
    public static let getStarted = HelpTopic(
        id: "get-started", kind: .getStarted, title: "Get started: from documents to an exported report",
        summary: "Ten steps that take a folder of documents to a cited, reviewed, exported report. Each step names the exact control. The isolated sample case (Help ▸ Replay the tutorial) walks the same path on bundled documents.",
        steps: [
            "Add documents. Open Evidence ▸ Sources and press “Add Folder…”. Files are read where they are; nothing is moved or copied. Supported: PDF, Word (DOCX), text and Markdown, RTF, ODT, EPUB, Excel (XLSX), CSV, ODS, PowerPoint (PPTX), email (EML, EMLX, MBOX), HTML, images and scans (PNG, JPG, HEIC, TIFF, WebP — read by OCR), audio and video (transcribed on your Mac while importing while “Transcribe audio & video” is on in Settings ▸ Modules, which it is by default), and ZIP archives. Older Office formats (DOC, XLS; PPT partly), Outlook files (MSG, PST, OST), Outlook for Mac archives (OLM), Lotus Notes databases (NSF) and RAR and 7z archives are read too, and the text of Keynote, Pages and Numbers files when “More file types” is on in Settings ▸ Modules; chat exports (WhatsApp, Signal, Slack) and copies of Messages databases and browser histories are read as conversations and visits. The indicator reads “Ready” when every file has been processed; a count “could not be read — see Needs attention” lists the files that failed and why.",
            "Start a case. Press “New case…” (in Cases, in the File menu, or in Professional Jobs after choosing your profession). Type the question the case is to answer, or a title, and press “Create case”.",
            "Bring documents into the case. Open the case and press “Add documents…”: the files you choose are read, join the case's workspace and are included in the case in one step, each with an intake record; a file the app could not read is added as not read, with why. When the case's workspace already holds documents the case has not decided on, “Review new documents” in Professional Jobs shows how many are in scope now, how many are new and how many stay excluded — nothing is included until you confirm. Jobs and answers read only the documents in the case’s scope.",
            "Run the first job. Each job card says what it needs and what it produces; press “Run”. A job that cannot run says why and what to do (for example, no documents in scope yet).",
            "Ask a question. Open Search and choose “Ask a question” (or “Ask about this case” in the case file, which asks over the case without leaving it), type the question and press “Send question”. With a case open the question is asked in that case; “Whole library” asks across everything. The answer is built only from the documents in scope; each claim carries a citation, and a question the documents do not answer is said to be unanswered rather than guessed. If an answer is wrong, press “This answer is wrong…” under it: your report is kept beside the answer on this Mac (never sent), and Settings ▸ Help & feedback exports your reports when you want to share them.",
            "Open the exact citation. Press the numbered citation chip under an answer (or “Open source” on a result row, “Open at this passage” under a closest-passage note) to open the original document with the cited passage highlighted. Read it: the quotation is checked against the document, but the document itself can be wrong, out of date or one side of a dispute. A recording opens paused at the cited time and an image shows the cited region outlined; a cited spreadsheet cell, slide or database row is named above the document (“Cited place not shown”) because the viewer cannot go there — find it by the cited words.",
            "Review the result. Press “Open result” on the job card; decide each row (Accepted / Rejected), or “Accept shown” / “Reject shown” where the job allows one decision over the rows shown, add a note, then “Save review”; “Mark completed” closes the review once every row is decided. Unreviewed rows are marked as such wherever they are carried.",
            "Choose what goes in the report. Press “Include in report” on a reviewed row (or “Exclude from report (reason = your note)”). Rows can also go to the case with “Add to case…” or “Add to chronology”.",
            "Export. In the case file’s “Log & exports” section press “Case file report…” (Markdown) or “Report as PDF or Word…” and choose where to save it. Each citation reads as the document's name and its page (or sheet and cell, slide, or time); where no page was recorded it says “page not recorded”, and the identifiers are listed in an appendix at the end. The report is checked once more against the current evidence as it is written, protected identities are kept out, and the export is recorded in the case log with its digest (the notice under the button says so). Reopen the exported file to confirm what the reader will see.",
            "Make a complete backup and keep the recovery key. Settings ▸ Your data: “Complete backup” writes the library and every original with its SHA-256; the recovery key shown there unlocks the backup on another Mac. Without the key an encrypted backup cannot be opened by anyone, including us."
        ],
        notes: [
            "The buttons use your own word for a case (Settings ▸ Your work), and Help names them the same way: a lawyer sees “New matter…”, “Ask about this matter”, “Search matter evidence” and “Auto-fill this matter”; someone sorting out their own dispute sees “New file…”, “Ask about my file”, and “Guided steps” for the jobs screen. They do the same thing for everyone.",
            "Private mode is the default: the app opens no connection for your documents. Online AI is optional — an AI plan (credits) or your own Anthropic key (billed by Anthropic) — asks once per case before that case's documents go, then sends your questions in that case without a further prompt, and is never switched on by subscribing alone.",
            "Before a subscription, and after one ends, every case stays readable and exports, backups, recovery, Help and the privacy controls keep working; only creating, editing and analysing wait for a subscription."
        ],
        controls: ["Add Folder…", "Ready", "New case…", "Create case", "Ask a question", "Ask about this case", "Whole library", "Add documents…", "Review new documents", "Run", "Send question", "Open source", "Open at this passage", "Open result", "Accept shown", "Reject shown", "Save review", "Mark completed", "Include in report", "Exclude from report (reason = your note)", "Add to case…", "Add to chronology", "Case file report…", "Complete backup"],
        destination: .work,
        keywords: ["quick start", "first steps", "tutorial", "beginner", "how to begin"]
    )

    // MARK: - Tasks (§6.6)

    public static let tasks: [HelpTopic] = [
        HelpTopic(
            id: "task-find-your-way", kind: .task, title: "Where things are: Cases, Evidence, Search and Outputs",
            summary: "Four areas hold an ordinary case from intake to report; Settings and Help sit under them, and every specialist screen is under Everything else and in the ⌘K palette. Nothing was taken away — a screen you used before opens in its new place.",
            steps: [
                "Cases (⌘1): start a case with “New case” (your own word — “New matter” for a lawyer), or open one to resume it. A case open here is the active case for Evidence, Search and Outputs. Projects that group several cases, and the caseload triage, are under “Projects”.",
                "Evidence (⌘2): add and review documents — Sources, Subjects, Reading quality and Reading progress, with the import queue. The line at the top says whether a case is open and how many of its documents are in scope or excluded; excluded documents stay excluded.",
                "Search (⌘3): “Find words” or “Ask a question”. With a case open both look only in that case (“This case”); choose “Whole library” to look everywhere. Nothing widens by itself. ⌘5 opens “Ask a question” directly.",
                "Outputs (⌘4): saved answers, saved questions, the Notebook and work products, and “Export timeline, people or documents…”. A case's own report is in its file ▸ Log & exports.",
                "Everything else (⌘6): timelines, dossiers, connections, findings, comparisons, Professional Jobs, Work Center, the registers and studios, audit and receipts, and archive analysis. ⌘7 opens the Timeline, ⌘8 Reading progress, ⌘9 Settings."
            ],
            notes: [
                "Screens you knew by their old names keep them in the ⌘K palette (for example “Sources”, “Library”, “Answers”, “Ask”), and a saved Back/Forward history or a link opens the same screen inside its area.",
                "A screen whose optional tool is switched off still opens, says that it is off and offers “Turn on in Settings ▸ Modules”; work made with it stays readable.",
                "In an open case, “Cases” (⌥⌘[) goes back to the list of cases; ⌘[ and ⌘] stay Back and Forward through the places you visited.",
                "Keyboard shortcuts before this change: ⌘1 Ask, ⌘2 Search, ⌘3 Timeline, ⌘4 Insights, ⌘5 Knowledge, ⌘6 Sources, ⌘7 Convert, ⌘8 Live, ⌘9 Settings. Insights, Knowledge and Convert are now under Everything else and in the palette."
            ],
            controls: ["New case", "Projects", "Find words", "Ask a question", "This case", "Whole library", "Export timeline, people or documents…", "Open this case's evidence", "Turn on in Settings ▸ Modules"],
            destination: .moreTools,
            keywords: ["navigation", "sidebar", "where is", "moved", "menu", "keyboard", "shortcut", "home", "files", "projects", "outputs", "more tools"]
        ),
        HelpTopic(
            id: "task-import-failures", kind: .task, title: "A file could not be read, a scan has no text, or a recording was not transcribed",
            summary: "Every file ends in one recorded state: read, kept but not read, or failed with a reason. Nothing is silently skipped and nothing is invented for an unreadable file.",
            steps: [
                "Open Evidence ▸ Sources. The indicator reads “Ready” when the folder is fully processed; a line “could not be read — see Needs attention” counts the failures.",
                "Open Needs attention for the file’s reason: corrupt or password-protected file, an unsupported format (PPT is read as text only, without its slide structure; DOC, XLS, MSG, PST, OST, OLM, NSF, RAR and 7z are read; Keynote, Pages and Numbers only with “More file types” on), a password-protected archive member (named as not read), a scan with too little text for OCR, or a recording that could not be transcribed.",
                "Scans: OCR quality follows scan quality. Tools ▸ Documents ▸ Improved text recognition lists weak scans and can save a searchable copy.",
                "Recordings: with “Transcribe audio & video” on (Settings ▸ Modules, the default) recordings are transcribed on your Mac while importing (Apple Speech, in the first language this Mac is set to use that it can transcribe on the Mac, otherwise English). With it off, recordings are catalogued and kept, and can be transcribed on demand in Transcripts. Transcripts are evidence of what the speech model heard, not a certified transcript. Video: MP4, M4V, MOV and AVI are transcribed; MKV and WebM files are kept with their length and tracks, but macOS cannot open them, so their sound is not read on this Mac — convert such a file to MP4 to have it transcribed.",
                "Fix the file (open it in its own app and re-save, remove the password, re-scan) and press “Read all folders”, or leave it: a failed file stays listed as failed so the gap is visible in the case."
            ],
            controls: ["Ready", "Read all folders", "Transcribe audio & video"], destination: .sources,
            keywords: ["ocr", "transcription", "unreadable", "password", "corrupt", "needs attention", "failed"]),
        HelpTopic(
            id: "task-search-and-refusals", kind: .task, title: "Search, ask, and understand an honest refusal",
            summary: "Search finds passages; Ask builds a cited answer from the documents in scope. When no passage supports an answer the app says so and shows the closest passage. Answers can still be incomplete or wrong — check the cited source.",
            steps: [
                "Search: plain words or the syntax `type:email`, `file:report`, `before:2024-06-01`, `after:2023-01-01`, `person:\"Ann Lee\"`, `org:acme`, `tag:urgent`, quoted phrases, `-word` to exclude. The coverage badge says how much of the archive the search covered.",
                "Ask: type the question and press “Send question”. The badge under the answer gives its status; “Evidence for this answer” lists each cited passage.",
                "A refusal (“Not an answer — the closest passage in your documents”) means no passage supported an answer. The closest passage is shown so you can judge for yourself; it is not presented as an answer.",
                "With “Answer general questions too” on (Settings), general knowledge appears in a separate block marked “Not from your documents” — no sources, may be wrong, never part of the evidence or any export."
            ],
            controls: ["Send question", "Evidence for this answer", "Not from your documents"], destination: .ask,
            keywords: ["refusal", "no answer", "search syntax", "coverage", "general knowledge"]),
        HelpTopic(
            id: "task-evidence-status", kind: .task, title: "Read an evidence status",
            summary: "Every fact carries how it is known. The statuses are explained under “Words the app uses”; this topic says what to do with each.",
            steps: [
                "Observed and Asserted: open the citation and read the passage; an asserted statement is proof that it was said, not that it is true.",
                "Derived: check the inputs (for example the invoice date and the payment term) — a derived date is only as good as them.",
                "Inferred: treat as a lead. Look for a document that states it directly before relying on it.",
                "Contradicted: both versions are kept; open Findings ▸ Contradictions and decide, recording why.",
                "Corroborated: counts independent documents. Copies, forwards and near-duplicates count once, and shared wording between two documents does not make them independent.",
                "Unverified evidence link: the quoted passage could not be found again in the current version of the source. It is shown as unverified and never carried into a report as verified."
            ],
            destination: .findings, keywords: ["observed", "asserted", "derived", "inferred", "contradicted", "corroborated", "unverified"]),
        HelpTopic(
            id: "task-people-and-namesakes", kind: .task, title: "People, organisations and namesakes",
            summary: "Spellings and aliases of one real person or company are combined into one entity; two different people with the same name must stay apart.",
            steps: [
                "Knowledge lists people and organisations with their aliases and counts; Dossier shows everything about one of them.",
                "Every automatic merge is listed under Knowledge ▸ Merged. If two namesakes were combined, press “Unmerge” — nothing is deleted, the split is recorded.",
                "A merge is a judgement about identity, not a fact in the documents; the audit log records who merged or unmerged and when.",
                "Erasing a person from a case keeps namesakes and evidence shared with other people (see “Erase, holds and what stays”)."
            ],
            controls: ["Unmerge"], destination: .knowledge, keywords: ["merge", "alias", "identity", "same name", "entity"]),
        HelpTopic(
            id: "task-statements-and-interviews", kind: .task, title: "Statements, interviews and who said what",
            summary: "Interviews are planned and recorded in the case file; statements carry the speaker only when the document attributes them.",
            steps: [
                "In the case file press “Plan interview”, then after the interview “Record confirmation” for the confirmed statement, and “Export statement for signature…” when a signature is needed.",
                "Speaker attribution follows the reporting verb in the document (“Lopez wrote…”). Where attribution is ambiguous the speaker is left unassigned rather than guessed.",
                "“How an account changed” (Tools ▸ Writing & checking) compares what a person said at different times; a changed account is shown as a change, not labelled a lie.",
                "Credibility notes (“Add credibility note”) are your assessment and are recorded as such, separate from the evidence.",
                "Case file ▸ Overview ▸ Drafts ▸ Interview plan: choose a person and press “Draft questions” (or “Draft questions with AI” in Online mode with document reading on). Each question rests on a quoted passage or on two documents that disagree; leading or accusatory questions are never proposed. “Add to interview” puts the question, with its quote, in the person's planned interview."
            ],
            controls: ["Plan interview", "Record confirmation", "Export statement for signature…", "Add credibility note", "Draft questions", "Draft questions with AI", "Add to interview"], destination: .cases,
            keywords: ["interview", "statement", "witness", "speaker", "attribution"]),
        HelpTopic(
            id: "task-chronology-and-hypotheses", kind: .task, title: "Build a chronology and weigh alternative explanations",
            summary: "Timeline orders every dated fact; Findings shows the chronology by status; Competing Hypotheses ranks explanations by how much evidence is inconsistent with each.",
            steps: [
                "Timeline: filter by date, entity or event kind; open an event for its participants and source. Date precision travels with the event (a month-only date is shown as such).",
                "From a job result, “Add to chronology” carries a reviewed row, with its citations and review state, into the case chronology.",
                "From a cited passage or a search hit, “Add to case chronology…” makes an entry in the case you choose, with the passage as its citation; the date is filled in only when the passage states one full date. A source the case does not include is refused, and the same passage is not added twice. In the case file's chronology, “Open source” opens the entry's passage.",
                "In the case file's chronology, the label beside the source (“quote found in source”, or why not) is the app's check of the citation; it is not a person's verification. “Mark verified…” records that you checked the entry yourself (your name, the date and the entry as it stood); “Withdraw…” takes the mark back with a reason. If the entry changes afterwards, the mark reads “Verified on an earlier version — check again”. Every mark and withdrawal stays in the entry's verification history and in the case log.",
                "Competing Hypotheses: list the explanations, mark each piece of evidence consistent, inconsistent or not assessed. The matrix prefers the hypothesis with the fewest inconsistencies and says when there is no preference; “not assessed” is never counted as neutral support.",
                "A gap in the timeline is a gap in the record, not proof that nothing happened; it tells you what to collect next.",
                "Case file ▸ Overview ▸ Drafts: “Draft from the documents” proposes a chronology of the defendants' dated steps, a cast of characters (officials listed apart from defendants and subjects, each role with its quote), and gaps and next leads (what the documents do not establish yet and the records that would settle it), from this case's documents only. In Online mode with document reading on, “Draft with AI” also has your AI reader read the passages cleared for the case; a proposal whose quote, date, person or role does not check out against the documents is not shown. Each item shows its quote and “Open source”; “Add to chronology” makes your chronology entry citing the passage (the same passage is not added twice), “Add to people” adds the person, “Add as task” makes a case task, “Reject” sets the item aside. Nothing is added until you accept it."
            ],
            controls: ["Add to chronology", "Add to case chronology…", "Open source", "Mark verified…", "Withdraw…", "Draft from the documents", "Draft with AI", "Add to people", "Add as task", "Reject"], destination: .timeline, keywords: ["ach", "hypotheses", "timeline", "chronology", "alternative explanation"]),
        HelpTopic(
            id: "task-money", kind: .task, title: "Money: amounts, duplicates, refunds and currencies",
            summary: "Amounts are read with their currency and the document they came from; matching figures are shown as matches for you to classify, never as proof.",
            steps: [
                "Fund Flow and DataLab show amounts with their source rows; the query above a DataLab table can be edited and re-run, and “Unresolved only” narrows to what still needs a decision.",
                "The same amount in two documents is a candidate duplicate, refund, instalment or coincidence. The app marks it as a match; you record which it is and why.",
                "Currencies are kept as written. Amounts are not converted between currencies, so a USD figure and an INR figure are never summed.",
                "Balances and tracing follow the rows you include; a tracing schedule lists the inputs it rests on so an omitted document is visible."
            ],
            controls: ["Unresolved only"], destination: .fundFlow, keywords: ["duplicate", "refund", "payment", "currency", "invoice", "tracing", "net worth"]),
        HelpTopic(
            id: "task-review-approve-export", kind: .task, title: "Review, approve, redact and export",
            summary: "Nothing is a finding until you review it; nothing leaves the case except through the one output route that re-checks citations and keeps protected identities out.",
            steps: [
                "Review each result (“Save review”); an unreviewed row carried anywhere stays marked unreviewed.",
                "“Include in report” (from “Add to case…” on a reviewed row) selects what the report contains; the case file report is built from the current evidence and lists its sources.",
                "Redaction removes text from a PDF for real (flattened and verified); if anything is still readable, no file is produced.",
                "Every export, copy and print of case content goes through one route: the content is frozen, each citation is re-verified, access is re-checked after the save dialog, protected identities are scrubbed, the file is written and read back, and the case log records it with its digest. A refused output is recorded too.",
                "Print is available only when the build is entitled to print; otherwise the app says so plainly and records nothing."
            ],
            controls: ["Save review", "Include in report", "Add to case…", "Case file report…"], destination: .cases,
            keywords: ["approve", "redact", "print", "copy", "report", "output"]),
        HelpTopic(
            id: "task-case-intake", kind: .task, title: "What a case takes in, and from where",
            summary: "Every item a case takes in has one intake record: how it arrived, who supplied it, who entered it, who it says wrote it, when it was captured and when it was received. Documents come in only by your decision or by a trusted-source policy that is named on each inclusion.",
            steps: [
                "Opening a case over a workspace includes what the workspace holds at that moment, under the policy “Documents in the case's workspace when the case was opened”. A document added to the workspace later, or a new version read later, waits in “Review new documents”.",
                "Items shared to the app from another app, captured, or imported from an iPhone or iPad after the case was opened are offered in the review too, unticked. Adding one also adds it to the case's workspace.",
                "To keep a document out, tick it, write the reason and press “Exclude ticked”. The exclusion is recorded in the case and stays: the review and the policies leave it out.",
                "A typed entry records separately who supplied it and who it says wrote it (open “Where it came from (optional)”). It stays your typed entry; it becomes verified only when a person marks it verified.",
                "Each read of your folders is an intake batch. Its receipt lists every file selected: received, already held, an exact duplicate, failed or not finished. The case overview shows how many of the case's documents trace to a batch, and which files of the latest batch could not be taken in."
            ],
            controls: ["Review new documents", "Exclude ticked", "Where it came from (optional)"], destination: .cases,
            keywords: ["intake", "import", "share", "duplicate", "version", "exclude", "policy", "supplied", "receipt", "batch"]),
        HelpTopic(
            id: "task-case-review-and-requests", kind: .task, title: "Work a case: review contradictions in place and follow up evidence requests",
            summary: "The case file keeps your place, shows what is waiting for you, lets you decide each contradiction where it is shown, and tracks what you asked custodians for until you decide it is complete.",
            steps: [
                "Cases ▸ open a case. Its Overview starts with “This case at a glance”: the question the investigation is to answer, what limits what the app could read (documents not allowed for the AI, references that no longer resolve, a check not yet run), how many contradictions and result rows wait for a decision, the open evidence requests with their missing items, and the next step. Choose a count or a next step to go where it is done: the contradictions count goes to the contradiction list, the job-result count opens Professional Jobs, the evidence-request count opens the Evidence tab. The case reopens on the tab, item, filter and search you left, after a restart too; “Return to the last source” opens the passage you last opened.",
                "Overview ▸ Contradictions: “Find contradictions” runs the rules on this Mac; with your AI set up it then shows “Look for conflicts with AI…” (what would be sent and the estimate — nothing is sent until “Run the look”), with AI off it says so and the rules alone run. Choose an item in the list; its passages, each with “Open source”, are shown beside it. Choose a reason when needed and “Confirm”, “Dismiss” or “Defer”. Dismissing needs a reason (different event, different person, changed estimate, transcription error, not enough context, or other with a note). Keys (also in the Contradictions menu, and while you type a note): ⌥⌘↓ and ⌥⌘↑ move through the list; ⌥⌘Y confirms, ⌥⌘N dismisses, ⌥⌘L defers.",
                "A decision is kept with the version of every document it rests on. Running the check again over the same documents keeps it; when one of the documents is revised the item comes back as “Reopened because … changed”, and the earlier decisions stay in its decision history. A dismissal changes neither document.",
                "What the rules compare, with AI off: amounts paid to a named person and losses in any currency the documents write (₹, Rs, INR, lakh and crore, €, £, $ and others) — only the same currency, never an amount that cannot be read without guessing; how many payments, or what total, a document says were made to someone against the case's money records (a witness's “one payment” against two recorded debits is raised, with both sides); dates of proceeding steps; ages; counts of victims and charges; who did an act; what recorded it; prison terms. They do not compare meaning in other words, places, descriptions of events, or amounts in different currencies. The screen says this beside “Find contradictions”; finding nothing does not show that the documents agree.",
                "A confirmed contradiction can be carried with “Add to chronology” or “Include in report”: every side's passage travels as a citation (both of a pair, all three or more of a larger conflict) with the decision it came from; nothing is retyped.",
                "Evidence ▸ Evidence requests: “Create request” with what is requested, the custodian, the allegation or question it serves, the expected items (one per month gives three monthly statements as three items) and a due date. When a document arrives, “Link received document” (or “Link” on a suggestion whose date or name fits a missing item); a copy of a document already received is shown as a duplicate and not counted. The row says what is still missing.",
                "“Record sent” and “Record reply” keep the history of asking and answering; “Draft request text…” prepares a letter to copy and send yourself — the app sends nothing. “Record decision” sets the request to fulfilled, partly provided, refused, cannot be obtained or cancelled; an arrival does not change it, and fulfilled with items still missing needs your reason. When material arrives after the linked allegation was decided, the request says it may need revisiting; the finding is not changed.",
                "Professional Jobs: the jobs of the next step are shown and the other phases are one click away; “Find a job” (⌥⌘F) searches every job by name, and “Show all jobs” lists the whole catalogue."
            ],
            controls: ["Find contradictions", "Open source", "Confirm", "Dismiss", "Defer", "Add to chronology", "Include in report", "Return to the last source",
                       "Create request", "Link received document", "Link", "Record sent", "Record reply", "Draft request text…", "Record decision",
                       "Find a job", "Show all jobs"],
            destination: .cases,
            keywords: ["contradiction", "conflict", "dismiss", "reopen", "resume", "evidence request", "custodian", "statement", "missing", "due", "collection plan", "jobs"]),
        HelpTopic(
            id: "task-ai-conflicts", kind: .task, title: "Look for conflicts of any kind with AI",
            summary: "Rules find the conflicts they were written for. With your AI set up, “Look for conflicts with AI…” asks it for conflicts of any kind in this case's documents — dates, amounts, counts, people and roles, places, order or cause, a document against a person's account, a statement against the money records, one source contradicting itself, a missing record, an explanation that does not fit, someone who could not have been there, or a kind the AI names itself. The app checks every quote before keeping anything, and you decide.",
            steps: [
                "Cases ▸ open a case ▸ Contradictions. This is the app's one way to look for conflicts with AI: “Find contradictions” leads here too once the rules have run. With AI off, the button explains how to set it up and the screen says “AI is off; rules checked: …” — the rules still run with “Find contradictions”.",
                "Choose “Look for conflicts with AI…”. Before anything is sent you see how many documents would go, which are withheld and why (privileged and restricted documents are never sent), whether the case is read whole or, when too large, only passages, and the cost estimate with your balance.",
                "Choose “Run the look”. The first time, you are asked once to allow the AI to read this case's documents. The rules run as well.",
                "Each finding the AI returns is kept only when every quote is found word for word in the document it cites, in this case, among the documents it was sent; a finding about someone a document does not name, with the same value on every side, a stated correction, a legal maximum, or a difference the rules already explain (a scheduled date, two messages' send dates, a range or bound, different victims or records) is dropped. The result line says how many were dropped and why any call failed.",
                "The list holds AI findings and rule hints together: “Found by AI · quote checked”, “Hint (rule-made, not checked)”, or “Found by AI · quote checked (a rule hint agreed)” when both found the same pair. A hint is not a finding: check its source. Use “Kind” to show one kind. Each item shows every side with its quote and “Open at this place”; an AI item also shows the AI's explanation and possible innocent explanations, labelled as the AI's.",
                "Decide each item: “Confirm”, “Dismiss” with a reason, or “Need more evidence”. An AI item is a proposal until you confirm it; a confirmed one can be carried with “Include in report”, every side as a citation — in the report, the case package and the PDF and Word files."
            ],
            notes: [
                "A failure, a refusal by the credit meter or your own monthly limit, or a cancel stores nothing from the AI, and the message says what happened. A result that comes back after the case was erased, closed or changed is not written.",
                "The AI's explanation, its innocent explanations and the confidence it states are its own words: they are shown, not checked. Only the quotes are checked. Finding nothing does not show that the documents agree."
            ],
            controls: ["Look for conflicts with AI…", "Run the look", "Find contradictions", "Kind", "Open at this place", "Confirm", "Dismiss", "Need more evidence", "Include in report"],
            destination: .cases,
            keywords: ["conflict", "contradiction", "inconsistency", "ai", "missing record", "omission", "alibi", "testimony", "records", "kind", "proposal", "verified quotes"]),
        HelpTopic(
            id: "task-case-map", kind: .task, title: "The case map: see a case's questions, evidence and decisions together",
            summary: "A map of one case: its question, allegations, hypotheses, documents, statements, events, contradictions, requests and report items, with the links between them and where each came from. It shows the case's own records — it decides nothing and copies nothing. It is on for every case; “Case maps” in the case's top bar turns it off, and the case sections stay available.",
            steps: [
                "Cases ▸ open a case: it opens on the map (“Case maps” in the case's top bar is on). “Case sections” returns to the tabs for this case (and “Case map” comes back). Turning “Case maps” off returns every case to its sections; nothing in any case changes.",
                "The top of the map stays in place: the case's title and stage, the question it is to answer (“More” shows it all), what the app could read, and counts — open questions, items awaiting review, outstanding requests, overdue actions. Choose a count to open exactly those items in the list. “What changed”, “Next action”, “Search this case” and “Return to overview” are beside them.",
                "Choose “Map” or “List” at any time: the list shows the same items with the same filters, and what you selected stays selected. The list works with the keyboard and VoiceOver.",
                "On the map: drag the background to move around, pinch or use “Zoom in” and “Zoom out”, “Fit all” to see everything shown, “Fit selection” for the selected item and what links to it. Drag an item to move it; “Pin” keeps it where you put it. A collapsed group shows how many items it holds; choose it to open it. Material nothing links to is listed under “Unlinked material”.",
                "When new material arrives, items already on the map stay where they are; new ones appear next to what they link to, or beside the map. “Arrange” tidies the selected item's branch or the whole view — it asks first, leaves pinned items alone, and “Undo” puts everything back.",
                "Opening, moving around or switching views reads this Mac's library only: nothing is sent anywhere."
            ],
            notes: ["The map shows at most 400 items in the visible area at once and says how many more there are; zoom in or use the list to reach the rest. The footer always counts what is shown, in collapsed groups, filtered out and hidden, against everything in the case. If a part of the case could not be read, the map says “Incomplete” and names it — that is never shown as an empty case.",
                    "A document in the case that the app could not read (a failed scan, a damaged or unsupported file) is on the map marked “Could not be read”, with the reason. It is never counted as read or searched: the search receipt lists it as not searched, the coverage as not read, and the brief names it. Add a readable copy, or read it again from Sources.",
                    "Tested sizes, on an M4 Mac with 16 GB (a test build of this version): a case of 5,000 documents, about 55,000 items and 62,000 links opens in about 6 s the first time and about 3 s after that; opening a branch and returning take well under a second. Larger cases are not refused, but they are not tested: they may be slower. Nothing is dropped to keep within a size — the map, the list and the brief always say how many items are not shown."],
            controls: ["Case maps", "Case sections", "Case map", "What changed", "Next action", "Search this case", "Return to overview",
                       "Zoom in", "Zoom out", "Fit all", "Fit selection", "Pin", "Arrange", "Undo", "Refresh"],
            destination: .cases,
            keywords: ["map", "graph", "canvas", "board", "visual", "relationships", "links", "layout", "list", "table"]),
        HelpTopic(
            id: "task-case-map-views", kind: .task, title: "Case map views: Overview, Questions, People, Evidence, Money, Chronology, Work, Findings, Changes",
            summary: "The strip above the map holds focused views of the same case. You move between them yourself; nothing moves on its own. Each keeps its own zoom, hidden items and collapsed groups, and Back returns to where you were.",
            steps: [
                "Choose a view in the strip, or “Previous view” and “Next view” (⌃⌘← and ⌃⌘→). Overview starts with the questions and what is unresolved; Questions adds the supporting and challenging material; People, statements and events; Evidence, documents, reports, points and exhibits; Money, money movements read from the documents (each in its own currency, not verified payments); Chronology, events with their evidence; Work, actions and requests with what they serve and wait for; Findings, report items and decided questions; Changes, items that changed since they were decided or carried.",
                "“Back” (⌃⌘[) returns to the previous view and selection, and “Forward” (⌃⌘]) goes where Back left. The line beside it shows where you are, for example Overview › A1 › Approval email.",
                "“Find on this map” finds items of the whole case by their words, including those in collapsed groups; “Waiting for me” keeps only items not yet reviewed, deferred, reopened or pending. It does not search inside documents — “Search this case” ▸ “Search case evidence” does.",
                "“Save view…” keeps the current view's kinds, filters, hidden items and collapsed groups under a name in the case's encrypted records; it appears at the end of the strip. Right-click a saved view to remove it. A view keeps references and settings only; it never copies the case."
            ],
            controls: ["Previous view", "Next view", "Back", "Find on this map", "Waiting for me", "Save view…", "Save view"],
            destination: .cases,
            keywords: ["view strip", "carousel", "overview", "questions", "people", "chronology", "findings", "changes", "saved view", "breadcrumb", "back"]),
        HelpTopic(
            id: "task-case-map-inspector", kind: .task, title: "The case map inspector: sources, state and actions for one item or link",
            summary: "Selecting an item or a link opens one panel: what it is, its recorded state, its exact wording, every source with its version and position, who recorded or proposed it, its review history, and the actions the case already has for it.",
            steps: [
                "Each source shows the document, the version and where in it (“Position unavailable” when only the document is known), with “Open source”. Every citation is listed, not only the first.",
                "A link says why it exists — the record it comes from, or the reason you gave — and who asserted it: you, a rule, or the AI reading (a proposal checked against the documents, never a decision).",
                "Contradictions: choose a reason when needed and “Confirm”, “Dismiss” or “Defer” — the same decision as in the case's contradiction list, kept with both documents' versions. A confirmed one can be carried with “Add to chronology” or “Include in report”, both passages included, nothing retyped.",
                "Documents: “Link to allegation…” (supports, challenges or mentions), “Link to hypothesis…” (for or against) and “Received for request…”. A whole document links without a passage and shows as unverified until a passage is chosen. Questions and hypotheses: “Create evidence request…”. Requests, entries and report items open in their case section.",
                "“Link to another item…” draws a typed link with your reason, for a connection no other record holds; “Withdraw link…” withdraws it with a reason and keeps it in the record. “Hide from this view” hides an item from this view only."
            ],
            notes: ["States are kept apart: not yet assessed, not supported by a verified source, source unavailable, restricted, needs review (changed since), could not be read. An investigator's note is always labelled a note and is never documentary support. Same name is not the same person: two people with one name stay two items, offered as “possibly the same person” until you decide."],
            controls: ["Open source", "Confirm", "Dismiss", "Defer", "Add to chronology", "Include in report", "Link to allegation…", "Link to hypothesis…",
                       "Received for request…", "Create evidence request…", "Link to another item…", "Withdraw link…", "Hide from this view", "Record link"],
            destination: .cases,
            keywords: ["inspector", "provenance", "source", "version", "locator", "position unavailable", "link", "rationale", "asserted", "note", "namesake"]),
        HelpTopic(
            id: "task-case-map-frames", kind: .task, title: "Open an item as a frame: go deeper and come back exactly",
            summary: "Any item on the map — a report, a point, a question, an action, a person, an event or a document — can be opened as a frame. The frame shows the item and everything it is related to: what it was taken from, its points, the questions and work raised from it and the results returned. There is no depth limit, and the breadcrumb returns you exactly to where you were.",
            steps: [
                "Select an item and choose “Open as frame” in the inspector (⌃⌘↩), or in the list choose “Open as frame” from the item's menu.",
                "Inside the frame, select any related item and open it as the next frame. The breadcrumb above the map lists every level.",
                "Choose “Case map” or an earlier frame in the breadcrumb, or “Up one frame” (⌃⌘↑), to return: the selection and the view of that level are put back as you left them.",
                "Each frame keeps its own positions. The same record can appear in several frames; it is one record, so a change to it shows in every frame."
            ],
            notes: ["A frame is a way of looking at the case's records; it copies nothing. A long frame lists its items a page at a time, and nothing is dropped.",
                    "When an item you are looking for is in a collapsed group, choose “Show on map” in What changed, or the “match(es) are in collapsed groups” link under Find: the group opens, the item is selected and the map is centred on it."],
            controls: ["Open as frame", "Up one frame", "Case map"],
            destination: .cases,
            keywords: ["frame", "drill down", "deeper", "breadcrumb", "return", "nested", "recursive", "reveal", "collapsed", "show on map"]),
        HelpTopic(
            id: "task-case-map-brief", kind: .task, title: "Brief the case: the recorded position, what is open, briefings and handover",
            summary: "“Brief” sums up the case — or one branch — from its own records: its purpose and scope, the current recorded position, what is unresolved, contrary material and open alternatives beside the position, material changes and next work. Every entry says why it is there and opens on the map. It works with AI off and ranks nothing away.",
            steps: [
                "In the case map's top bar choose “Brief”. For one branch, select an item and choose “Brief of this branch” in the inspector; “Brief of the whole case” goes back.",
                "Each entry has “Show on map”: the map opens the record wherever it is — out of a frame, a collapsed group or a folded branch — and selects it. “Set aside from the brief…” leaves the record and its evidence in the case and lists it under “Set aside”; “Bring back” returns it.",
                "“Where the material stands” counts the material by evidential state (reported, supported, challenged, not yet assessed, reviewed, concluded) and, separately, the work (open, blocked, finished). There is no percentage: finishing work does not answer its question.",
                "“Your brief” holds your own structured brief — purpose, current position, unresolved, alternatives, next work — in versions. “Save as a new version”, then “Accept this version”. An accepted version is never edited; when the case changes later, it says it was written before those changes.",
                "“Briefings” builds a path for a handover or a review: “Create briefing”, then “Add step” (the selected item, the open branch or a saved view) or “Add note”. Each step opens into the map. A live briefing marks steps that changed since they were added; “Freeze this briefing” keeps every step exactly as it is now.",
                "“Since you were here” shows where you were (“Resume”), what is new to you, what is waiting for a review decision, work due and blocked work. Seeing a change is not reviewing it."
            ],
            notes: ["Briefs, briefings and set-aside decisions are kept in the case's encrypted records, erased with the case and carried in its backup. A frozen briefing is refused if the case changed after the map was read — choose Refresh and freeze again."],
            controls: ["Brief", "Brief of this branch", "Brief of the whole case", "Show on map", "Set aside from the brief…", "Bring back", "Save as a new version",
                       "Accept this version", "Create briefing", "Add step", "Add note", "Freeze this briefing", "Resume"],
            destination: .cases,
            keywords: ["brief", "summary", "orientation", "handover", "briefing", "dossier", "position", "alternatives", "contrary", "since last", "return", "resume"]),
        HelpTopic(
            id: "task-case-map-arrange", kind: .task, title: "Shape the map: fold branches, place items in frames, choose several, revise links",
            summary: "Fold what hangs under an item into its card, put an item into another item's branch, choose several items to arrange or pin together, see the same records as a table or a timeline, and correct a link without losing its history. None of these changes evidence.",
            steps: [
                "Select an item and choose “Fold branch” (on the map's controls or the list's menu). Its card then counts what it holds and how many are new, blocked or waiting for review; folds nest, and “Unfold branch” opens one level.",
                "“Place in frame…” puts the selected item into another item's branch. It stays one record and appears in every branch it is placed in; a branch can never end up inside itself. Select the “placed here” link and choose “Remove from this branch…” to undo it with a reason.",
                "⌘-click items on the map, or choose “Choose with others” in the list, then use Arrange ▸ “Arrange the chosen items”, “Pin the chosen items” or “Unpin the chosen items”. Undo puts them back.",
                "“Show as” switches between Map, List, Table and Timeline. In the timeline, choose a date or amount band: the same records are highlighted in all four; “Clear range” stops it. Dates keep their recorded precision and amounts their own currency.",
                "Select a link you drew and choose “Revise link…” to correct its type, reason, certainty or period: the earlier link is kept, withdrawn with your reason, and “Show revision history” lists the chain. For two people with the same name choose “Record as the same person…” or “Record as different people…”; neither merges them, and “Withdraw decision…” undoes it.",
                "Zoom in for more on each card (state, date, amount, sources, first line); zoom out for less. “Coverage” lists every store of the case with how many of its records are on the map, and a person, an interview or the case lists its “Other records” in the inspector, read when you open them. “Save view…” also keeps the frames that are open."
            ],
            controls: ["Fold branch", "Unfold branch", "Place in frame…", "Remove from this branch…", "Choose with others", "Arrange the chosen items", "Pin the chosen items",
                       "Unpin the chosen items", "Clear range", "Revise link…", "Show revision history", "Record as the same person…", "Record as different people…",
                       "Withdraw decision…", "Coverage", "Forward"],
            destination: .cases,
            keywords: ["fold", "nest", "branch", "place in frame", "multi-select", "table", "timeline", "distribution", "amount", "revise", "certainty", "coverage", "same person"]),
        HelpTopic(
            id: "task-case-map-report-points", kind: .task, title: "Work from a supplied report: points, questions, actions and results",
            summary: "Record a supplied report (a laboratory, expert or audit report) as a report of the case, take its points one by one with the exact words from the source, and open questions and actions from each point. A completed action's result is recorded as a result report with its own points, so the work can go as deep as the case needs. Everything works with AI off.",
            steps: [
                "Select the report's document on the map and choose “Record as a supplied report…”: its title, producer, author, material examined, date as written, methods and stated limitations.",
                "Select the report and choose “Add point…”: the kind (claim, finding, recommendation or allegation), your statement of the point, and the exact words you selected in the source. The words are checked in the report's own document and pinned to their passage; words that do not verify are kept and labelled unverified.",
                "Select a point and choose “Add qualification…” for an uncertainty, limitation, exclusion or condition. It is shown with the point everywhere, so a conditional result does not read as unconditional.",
                "From a point choose “Ask a question about this point…” (an open question of the case) or “Create action…” (a task with its purpose, expected result, responsible person and reviewer). From an action, “Create child action…” adds work under it.",
                "When the work is done choose “Record result…”; add the result's points and open deeper work from them. “Submit result for review”, then “Accept result” or “Return for more work”, and “Record outcome…”.",
                "“Add section…” records a heading of the report so points can sit where the report put them. “Suggest points (rule-based, AI off)” reads the report's own passages by fixed rules and lists candidate sentences: “Accept as a point” records it with its exact words, checked in the document; “Dismiss” sets it aside. Suggesting again never repeats a sentence and never changes a point you accepted.",
                "From a point, “Request evidence about this point…” opens an evidence request linked to it. The same point can be used in a question, a person, a chronology entry, a money movement or a briefing without copying it; each use says when the point changed since.",
                "On an amendment, “Compare with the earlier report” lists changed wording, added and removed qualifications and changed details, and marks the work resting on a changed point as needing review. Nothing you decided is changed.",
                "“Add supplied table, figure or media…” keeps what the specialist supplied with the report. It is shown as supplied: the app did not perform the acquisition or the analysis and cannot reproduce it."
            ],
            notes: ["A point is what the report says, not that it is true. “Accept point” records your decision; an accepted point is not changed by any later step — reopen its review first.",
                    "The outcome is separate from the task's status: a completed action can leave its question open. If you review your own work, it is recorded as self-review; working alone needs no second name.",
                    "When the report's document is read again, its points stay and are marked “Needs review — changed since” until you check the passage in the new version. An amendment is recorded as a new report (“Record an amendment or supplement…”); the first report is kept."],
            controls: ["Record as a supplied report…", "Add point…", "Add qualification…", "Ask a question about this point…", "Create action…",
                       "Create child action…", "Record result…", "Submit result for review", "Accept result", "Return for more work", "Record outcome…",
                       "Accept point", "Reject point", "Record an amendment or supplement…", "Add section…", "Suggest points (rule-based, AI off)",
                       "Accept as a point", "Dismiss", "Request evidence about this point…", "Compare with the earlier report", "Add supplied table, figure or media…"],
            destination: .cases,
            keywords: ["report", "forensic report", "expert report", "point", "finding", "claim", "recommendation", "qualification", "condition",
                       "limitation", "child action", "result", "outcome", "self-review", "solo", "amendment", "supplement"]),
        HelpTopic(
            id: "concept-case-map-legend", kind: .concept, title: "Case map legend: icons, lines and states",
            summary: "“Legend” at the foot of the map is always available. Each kind of item has its own colour, shape and icon (or emoji, if you choose them under Settings ▸ Your work ▸ Pictures on the map); each kind of link its own colour and line — solid, dashed or dotted — with an arrow that ends on the item it points to, a ✕ where something challenges or contradicts, and a ✓ on an approval; each state its own symbol. Every item has the same size, and a line's width comes from its kind — except money lines, which are thicker for a bigger payment (up to a limit, within one currency) and carry the amount in words. Size, position, colour, the number of links and how tidy the map looks say nothing about whether something is proved. Ten citations of one source are not ten sources. Rest the pointer on an item or a line to see its card: what it is, its sources with their pages, its state, and who recorded it; Space shows the same card for the selected item.",
            controls: ["Legend"],
            destination: .cases,
            keywords: ["legend", "icons", "lines", "dashed", "dotted", "arrow", "states", "colour", "color", "emoji", "hover", "card", "found in documents"]),
        HelpTopic(
            id: "concept-source-words-and-copies", kind: .concept, title: "Original words, recognized text, your statement — and copies of one source",
            summary: "Every cited passage says what kind of text it is, so the source's own wording is never confused with a reading of it or with your summary of it. Copies of one document count as one source.",
            steps: [],
            notes: [
                "The badge under a cited passage says how its words were obtained: “Original text” (the file's own text), “Recognized text (OCR)” (read from an image of the page — check the original image), “Transcribed” (from a recording), “Typed entry” or “From an external service”. Under it: the reader and its version, the recognition engine and its version, when the text was extracted, the source version and how completely the source was read.",
                "A point's statement is marked “Investigator's statement”: it is your wording of what the report says. The exact quoted words stay as they were recorded — rewording a statement, a chronology entry or a report item never changes its quotation or citation.",
                "Quoted words cut from a longer sentence are checked against that sentence. If the cut leaves out a “not”, who said it (“he said that…”), an uncertainty, a plan or a condition, the point shows it as a qualification with the full sentence, and it is not shown as a plain verified passage.",
                "A citation must support what it is attached to: when a chronology entry or report item is re-checked (before every export), an amount, a dated day or a name it states that the quoted words do not state, the opposite negation, or unrelated subject matter makes it unverified, with the reason. The quote being genuine is not enough.",
                "“Source dependence” in the inspector lists the other copies of the same document in the case (identical content, or one message thread with its forwards and replies) and every other record citing it. Copies and repeated references are one evidential origin — they are not independent corroboration."
            ],
            destination: .cases,
            keywords: ["provenance", "ocr", "recognized", "transcribed", "original text", "statement", "paraphrase", "summary", "quotation", "truncated",
                       "negation", "reported speech", "attribution", "qualifier", "copies", "duplicates", "corroboration", "independent", "occurrences", "dependence"]),
        HelpTopic(
            id: "task-case-map-reset-view", kind: .task, title: "Reset the case map view",
            summary: "“Reset view” puts the current view's zoom, filters, hidden items and collapsed groups, and the map's positions and pins, back to their starting state. It removes or changes no case record, decision, link or document.",
            steps: ["At the foot of the map choose “Reset view”. The items are placed afresh around their questions; your saved views and your links stay."],
            controls: ["Reset view"],
            destination: .cases,
            keywords: ["reset", "layout", "positions", "start again", "messy"]),
        HelpTopic(
            id: "task-case-map-draw-lines", kind: .task, title: "Draw, correct and undo lines on the case map",
            summary: "You can draw a line between two items of a case by hand, say where it is said (a passage of the case) or that it is your own judgement, withdraw it with a reason, and undo it. A line the app drew from the records can be hidden when it is wrong; the record it comes from is not changed.",
            steps: [
                "Rest the pointer on a card (or select it): a small link handle appears on its right edge. Drag from it to another card and let go. With the keyboard, select the item and press L (or choose “Link to another item…” in the details) and pick the other item from the list.",
                "In the editor choose the kind of line — only kinds that fit the two items are offered, each with its line and verb — and, if you like, your own words on the line (up to 80 characters), how certain it is and when it holds.",
                "Under “Where is this said?” type words from the passage and choose Find, then pick the passage; or choose “None — my own judgement”, and the line is drawn dotted as “Your link — no source cited”. Give your reason and choose “Record link”.",
                "“Withdraw link…” in the details withdraws one of your lines with your reason; it stays in the case record, counted as withdrawn. Undo (⌃⌘Z) withdraws a line you just drew with the reason “Undone”, or puts back the link you just revised.",
                "On a line the app drew from the records, choose “This automatic line is wrong…” and give your reason: the line is hidden and counted under the map (“automatic lines you dismissed”), and the details say where to correct the record itself. Choose the count to show a line again."
            ],
            notes: ["A line records a stated connection and your reasoning. It is not evidence and it decides nothing."],
            controls: ["Link to another item…", "Record link", "Where is this said?", "Withdraw link…", "This automatic line is wrong…", "Undo"],
            destination: .cases,
            keywords: ["draw", "line", "link", "connect", "drag", "handle", "source", "passage", "own judgement", "withdraw", "undo", "dismiss", "wrong line"]),
        HelpTopic(
            id: "task-case-map-draw-story", kind: .task, title: "Draw the story: the lines your records prove, and the AI's suggestions",
            summary: "“Draw the story” at the top of the case map draws every line the case's records prove — no AI, nothing sent — and then, when the AI may read this case, asks it to suggest more lines. A sheet says what was drawn. The AI's lines are suggestions: violet, dashed, with a sparkle, until you decide each one.",
            steps: [
                "Choose “Draw the story” (in a lawyer's matter “Draw the matter's story”; for your own file “Draw my file”). The lines your records prove are drawn at once.",
                "When the AI may read this case, the app first shows what it would read besides the documents you allowed. Choose “Send and run”, or “Only the lines my records prove” to send nothing. With AI off, the sheet says “AI is off — only lines your records prove were drawn”.",
                "The sheet “What was drawn” counts the lines from your records, the AI's suggestions (how many cite a passage and how many do not) and what was not drawn. Choose “Review them one by one”, or Done.",
                "Each suggestion's card shows the passage it cites. Accept makes it your line, solid in its kind's colour with the same passage; “Correct…” opens the link editor on it; Reject removes it, and it is not suggested again unless the documents change; Later keeps it for later. In the one-by-one review: ⌘↩ Accept, ⌘E Correct, ⌫ Reject, Space Later.",
                "A suggestion for which no passage was verified is a model hypothesis: it is drawn only when “Show unsupported suggestions” (under the map) is ticked."
            ],
            notes: ["The lines your records prove are also drawn after Auto-fill and after documents are added to the case, without AI.",
                    "A suggestion is never a finding, and accepting it does not decide any question."],
            controls: ["Draw the story", "Send and run", "Only the lines my records prove", "Review them one by one", "Accept", "Correct…", "Reject", "Later",
                       "Show unsupported suggestions"],
            destination: .cases,
            keywords: ["draw the story", "story", "suggest", "suggestion", "ai lines", "connect the dots", "accept", "reject", "later", "hypothesis", "violet", "dashed"]),
        HelpTopic(
            id: "concept-case-map-lines", kind: .concept, title: "Lines on the map: what each line says, and how a busy map stays readable",
            summary: "Every line on the case map comes from somewhere you can see: a record of the case, a line you drew (with the passage that says it, or marked as your own judgement), a line the app read from the records (“a hint, not a finding”), or an AI suggestion (violet and dashed, until you decide it). Rest the pointer on a line to see its card: what it joins, why, who drew it, and its sources with their pages.",
            steps: [
                "Each kind of line has its own colour and dash, with an arrow that ends on the card it points to: green “supports”, red dashed “challenges” with a ✕, purple “approved” with a ✓, mint money lines from who paid to who received it (thicker for a bigger payment in one currency, with the amount written on it), cyan dotted “emailed”, indigo “parent of” and “married to” in a family tree.",
                "Zoom in to read the words on every line. At the middle zoom, lines of one kind between the same two cards are drawn as one line with how many (“×3”; money says “3 payments”). Zoomed right out, the map draws one line between two areas (two lanes of the Story, two groups) with how many lines it stands for.",
                "When more than 400 cards are in view, cards of one kind in one area are drawn as one bubble, for example “people ×37”. Choose the bubble to open it.",
                "At most 1,500 lines are drawn in the visible area. The selected and hovered item's lines come first, then contradictions, money, AI suggestions, evidence, work and the case's structure. The map says how many lines it held back; zoom in, or use the list, which always has every line."
            ],
            notes: ["A line, a bundle or a bubble is a way of drawing records the case already holds. It is not evidence and it decides nothing; its width and colour say what kind of line it is, never whether something is proved."],
            controls: ["Zoom in", "Zoom out", "Legend", "Fit all"],
            destination: .cases,
            keywords: ["lines", "links", "arrows", "bundle", "bubble", "cluster", "held back", "display limit", "too many", "busy map", "money line", "×"]),
        HelpTopic(
            id: "task-case-map-story-layouts", kind: .task, title: "The Story view: your profession's layout, and the family tree",
            summary: "A case opens on its Story: the whole case laid out the way your work reads it. An investigator sees the question on top, people on the left, money from left to right, documents on the right and a timeline at the bottom. A forensic accountant sees the money trail, a lawyer the issues and their proof, a journalist or researcher claims and their sources, and a genealogist the family tree. Choose another layout under “Layout”.",
            steps: [
                "Choose “Story” in the view strip, then a layout under “Layout”: Story, Money trail, Issues and proof, Claims and sources, Timeline, Why it happened, or Family tree. Your own moves in one layout are kept for that layout only; your hand-placed Overview is never changed.",
                "Family tree: draw a “parent of” line from a parent to a child, or a “married to” line between two people — drag from a person's link handle to the other person, choose the kind, and under “Where is this said?” pick the passage of the register, certificate or census that says it. Parents sit above their children and spouses side by side.",
                "Every relationship cites its source; conflicts are shown, not resolved by the app. When two records name different parents for one child, all of them stay in the tree, a red ✕ sits above the child and its card says “Parents conflict — both shown”. A line drawn with no source says “No source cited”.",
                "Why it happened: the app puts nothing on a bone. Drag an item onto People, Process, Policy or Place and systems when you have found it is a cause; it stays on that bone and leaves the tray."
            ],
            notes: ["A layout is a way of looking at the case. It moves no record and decides nothing."],
            controls: ["Layout", "Where is this said?", "Record link"],
            destination: .cases,
            keywords: ["story", "layout", "family tree", "genealogy", "parent", "spouse", "married", "generation", "gps", "proof standard", "fishbone", "money trail", "issues", "timeline"]),
        HelpTopic(
            id: "task-case-map-replay", kind: .task, title: "Replay the story: the case in date order",
            summary: "“Replay the story” under the Story shows the case as it happened: each item appears on its date, lines draw when both their ends are there, and money moves on each payment. The view never moves by itself. With Reduce Motion on, the replay is a step-through: Next and Previous move from date to date.",
            steps: [
                "In the Story choose “Replay the story” (⌃⌘R); with Reduce Motion on the button says “Step through the story”.",
                "Use “Previous step” and “Next step” (⌥⌘← and ⌥⌘→), the speed (1×, 2× or 4×) and the slider to move through the dates. The words beside them say which step and date you are on, and what it brings.",
                "At each date only what is dated on or before it is shown; items with no date appear at the end. Choose “Stop replay” (⌃⌘R) to see the whole map again."
            ],
            notes: ["A replay shows the dates as they were recorded, at their own precision. It changes no record."],
            controls: ["Replay the story", "Step through the story", "Previous step", "Next step", "Stop replay"],
            destination: .cases,
            keywords: ["replay", "play", "animation", "step through", "date order", "timeline", "reduce motion", "playhead"]),
        HelpTopic(
            id: "task-case-changes", kind: .task, title: "What changed in a case since you last looked",
            summary: "The case map's “What changed” lists this case's own changes since your seen position — documents admitted, excluded, revised, readable or not; links added or withdrawn; reviews decided or reopened; request receipts and decisions; tasks; questions, hypotheses and findings revised; outputs released; stage changes; detections that appeared or are no longer detected. Each says where it comes from. Seeing a change is not reviewing it.",
            steps: [
                "Open a case (it opens on the map), then choose “What changed” in the case map's header (the number is how many changes are new). The case overview also shows “What changed since you last looked”; “Show what changed…” opens the same list.",
                "Each entry names its kind, when it was recorded, who made it and where it comes from: “Recorded when it happened” (written with the change itself — the case log, the scope log, the request history, a review decision) or “Derived from …” (worked out from the records, such as a newer version of a document or a task's status compared with your seen position).",
                "For a changed document, “What rests on it” lists the items that cite or link to it, with how they depend on it, and the items linked to those as “may need review”. Their decisions stay as recorded; review them yourself.",
                "“Show on map” selects the item. “Show the Changes view” opens the map's Changes view, which shows the changed items and those resting on changed evidence.",
                "“Mark as seen” moves your seen position for this case to now. It does not review, accept or decide anything, and it writes nothing in the case record."
            ],
            notes: ["A possible contradiction that disappears is shown as “No longer detected — not resolved”: nobody decided it. If the changes cannot be read, the list says so — it does not show “nothing changed”. If a part cannot be read, the list names it as incomplete."],
            controls: ["What changed", "Show what changed…", "What rests on it", "Show on map", "Show the Changes view", "Mark as seen", "Refresh"],
            destination: .cases,
            keywords: ["changes", "what changed", "new", "since", "seen", "acknowledge", "revised", "reopened", "no longer detected", "impact", "depends"]),
        HelpTopic(
            id: "task-case-history", kind: .task, title: "Changes over time: every version of the case map",
            summary: "Every change to a case is kept as a version, like the pages of a diary: one is recorded by itself when a burst of work goes quiet (about 45 seconds after the last change, or when you close the map, open another case, lock the screen or switch to another app), and you can record one or name a milestone. Each version names the one before it and what made it — “3 links drawn, 1 link withdrawn, 12 cards moved, Auto-fill added 4 chronology entries” — and who. A version can be opened read-only, stepped through and compared. History starts when this version was installed: earlier map states were not recorded and are not reconstructed.",
            steps: [
                "Choose “Changes over time” in the case map's header. The first line says from when map states are recorded (“Full map state not recorded before …”). “Every version” lists them by day, each with what made it and who.",
                "“Record the current state” keeps the map as it is now — its items, links, review states and layout. Type a name and choose “Name a milestone” to keep it as a milestone (for example “Interviews done”).",
                "“Open (read-only)” shows that version on the map with a bar: “Earlier version” and “Later version” (⌥⌘← and ⌥⌘→) or the slider step through every version. Nothing can be changed while one is shown — not positions, pins, links, reviews or views. “Return to current” brings back the case as it is.",
                "“Compare” on one version and then on another lists what was Added, Changed, Withdrawn, Moved on the map and what Needs review between them; “Compare with current” compares a version with the case now. Items are matched by their record, not by their title."
            ],
            notes: ["Only recorded states can be opened. A recorded state holds what was recorded by then: evidence recorded later is not in it, even when the event it describes is earlier — the item keeps its event date and, separately, when it was recorded. If a source version a state cited is no longer in the library, its words are not shown and the current version is not shown in its place.", "A recorded state keeps the names and quoted passages of the documents it cited. If you later remove a document with “Stop and forget”, the state hides its words on screen, but they stay in the recorded state in the case's encrypted records — and in backups — until you erase the case, a person it names, or all data.", "Recorded states are kept in the case's encrypted records; erasing the case removes them, and erasing a person clears the states that name them (in their content or their milestone name), keeping only a note that a state existed."],
            controls: ["Changes over time", "Record the current state", "Name a milestone", "Open (read-only)", "Earlier version", "Later version", "Compare", "Compare with current", "Return to current"],
            destination: .cases,
            keywords: ["history", "checkpoint", "milestone", "snapshot", "past", "earlier", "compare", "read-only", "baseline", "what was known", "return to current",
                       "version", "versions", "changes over time", "timeline", "step through", "like git"]),
        HelpTopic(
            id: "task-map-changes-on-the-map", kind: .task, title: "See on the map what changed between two versions",
            summary: "While a version is open, “Show what changed” draws the changes on the map itself: what was added has a green outline, what was withdrawn is shown as a faded red dashed ghost where it was, what changed has an amber outline (hover over it for what changed), and a card that moved has a faint arrow from where it was. A legend in the corner says what each mark means and how many there are. “Put the cards back as they were” and “Save this version as a view” work from the same bar.",
            steps: [
                "Open a version from “Changes over time” (“Open (read-only)”, or “Show changes on the map” to open it with its changes shown).",
                "Tick “Show what changed”. Choose “the version before” to see what this version changed, or “this version to now” to see everything that changed since. Step with “Earlier version” and “Later version”: the changes follow.",
                "Hover over a card or a line marked “Changed” to read what changed (its state, its wording, its sources, its review). “Hide changes” stops drawing them.",
                "“Put the cards back as they were” moves the case's cards back to where they were in this version. It is recorded as a new version, and on the case as it is now Undo puts the cards back where they were. No record, link or decision changes.",
                "“Save this version as a view” saves a view of the Overview that shows only the items this version had that are still in the case."
            ],
            notes: ["Changes are drawn on the Overview, where cards keep the places you gave them; the Story lays its cards out by itself, so the map switches to the Overview to show them.",
                    "Versions are read-only. Records and decisions are never rewritten: putting cards back and saving a view each add something new, and the earlier versions stay as they were."],
            controls: ["Show what changed", "Show changes on the map", "Hide changes", "Put the cards back as they were", "Save this version as a view"],
            destination: .cases,
            keywords: ["diff", "changes", "map change view", "added", "withdrawn", "moved", "ghost", "compare versions", "restore positions", "put back", "undo layout"]),
        HelpTopic(
            id: "task-map-where-track-was-lost", kind: .task, title: "Where track was lost",
            summary: "“Where track was lost” in “Changes over time” lists places in the case's history worth a second look: a question with no new evidence, link or decision for two weeks or more while other work went on; a line or an item withdrawn with nothing in its place; a document that changed or could no longer be read under items still resting on it; a decision reversed; a long stretch with no change recorded at all; items hidden from a view. Each opens the version where it starts.",
            steps: [
                "Choose “Changes over time”, then “Where track was lost”.",
                "Read each entry; “Open that version” opens the version where it starts on the map, with what changed from the version before it."
            ],
            notes: ["These are patterns in the recorded versions, not conclusions about the case: a quiet question may have been set aside on purpose. Nothing here is decided for you, and nothing is counted as a percentage.",
                    "Hiding an item is a setting of your view and is not kept in the versions, so the list can say how many items are hidden but not when they were hidden."],
            controls: ["Where track was lost", "Open that version"],
            destination: .cases,
            keywords: ["lost track", "dropped", "stalled", "quiet", "forgotten", "gap", "reversed", "withdrawn", "where did we lose track"]),
        HelpTopic(
            id: "task-case-record-check", kind: .task, title: "Check one case's record in the audit trail",
            summary: "The Audit screen's “Check this case's record” seals what was just recorded, checks the whole integrity chain and says, for the case you choose, how many of its recorded events are sealed, how many are waiting for the next seal, and whether any were changed or removed after they were sealed. The case's actions, its map links and their withdrawals, every card moved, dismissed lines, versions and Auto-fill runs are each sealed as their own events.",
            steps: [
                "Open Audit, choose the case under “One case's record” and press “Check this case's record”.",
                "“Waiting for the next seal” is not a fault: events are sealed a few seconds after a change. “Changed after it was sealed” or “missing” means the record no longer matches its seal — look at it before relying on the case."
            ],
            notes: ["The check is tamper-evident, not tamper-proof: it shows whether sealed records changed since they were sealed, not whether what was recorded is true. A removed event no longer says which case it belonged to, so a missing event is reported as “this case or another one”."],
            controls: ["Check this case's record", "Verify integrity"],
            destination: .audit,
            keywords: ["audit", "audit trail", "integrity", "seal", "sealed", "tamper", "verify", "case record", "check case"]),
        // Case workflow (owner 2026-12-10): "we need each case inner workflow to be saved as well so user can later manipulate them".
        HelpTopic(
            id: "task-case-way-of-working", kind: .task, title: "The way a case is worked: its plan, questions and tasks in one place",
            summary: "Case tools ▸ Way of working shows how this case is worked, from what the case already holds: its plan, its questions with their state, its tasks in your order with their status, due date and who does each, the automation setting, the saved views and the templates the case used. Change any of it there. Nothing is deleted: a task or a question you no longer need is withdrawn with your reason and stays in the case, every change is in the case log, and each task keeps its own history.",
            steps: [
                "Open the case, press “Case tools” (⌃⌘T) and choose “Way of working”. “Steps and plan” is the way of working; “Automation” is what the case's rules may do by themselves.",
                "Reorder the tasks with the up and down arrows beside each one (or the VoiceOver actions “Move up” and “Move down”). The order is recorded; every earlier order is kept.",
                "“Change…” on a task renames it, changes who does it, sets or moves its due date, changes its status, or withdraws it with a reason. A withdrawn task can be reopened.",
                "A due date a template proposed shows as “Proposed due” until you press “Confirm due date”.",
                "Open “History” under a task to see every change to it: its status before and after, each due date set or moved, who does it and its name — with who made the change and when. The same changes are listed in What changed.",
                "“Change…” on an undecided question rewords it (the earlier words are kept) or withdraws it with a reason. Edit the plan and press “Save plan”."
            ],
            notes: ["The map's layout is a setting of the map on this Mac: choose it beside the map's strip. Saved views are made on the map."],
            controls: ["Way of working", "Steps and plan", "Change…", "Confirm due date", "Save plan", "Withdraw task…", "Withdraw question…", "Save wording"],
            destination: .cases,
            keywords: ["workflow", "way of working", "playbook", "plan", "tasks", "reorder", "order", "due date", "assignee", "who does it", "task history", "withdraw", "steps", "checklist"]),
        // CS2 (owner 2026-12-10): each case keeps its own professional context.
        HelpTopic(
            id: "task-case-professional-context", kind: .task, title: "A case's professional context: profession, assignment, country and procedure",
            summary: "Each case keeps its own professional context: the profession it is worked as, the assignment (for example litigation, a complaint investigation or fact-checking), the country, a court, state, regulator or institution when the assignment needs one, and the procedure it follows — “General workflow” until a verified procedure for that country and assignment exists. The case keeps it wherever it is opened: in another window, from a link, after a restart, after a restore on another Mac, or after you change your own preferences. Your preferences only fill in new cases.",
            steps: [
                "When you make a case, the New case sheet asks “How this case is worked”: the profession, the assignment and the country, filled in from your preferences and your recent cases. A court, state, regulator or institution is asked only when the assignment needs it. For a case that spans countries choose “International or several countries” and list the other obligations.",
                "The line under the case's name shows its context. Press “Change…” to change it: you see what the change affects — the professional jobs and outputs offered, the words the case uses, the steps — and what stays as it is (the evidence, the documents, who may open the case, documents already issued, Work Center runs already started). Give a reason and press “Record the change”. Every earlier context is kept; “History” lists them.",
                "If someone else changed the context while you were deciding, your change is not recorded: you see the context now in force and can decide again.",
                "A case made before the app kept contexts shows “Professional context not confirmed yet” and uses the general workflow. Press “Confirm…” to set it once; the app may suggest a profession from your earlier choice for that case, and says where the suggestion comes from. It never uses this Mac's country for an older case.",
                "Set where you mostly work in Settings ▸ Your work (“Where you mostly work”). It is suggested from this Mac's region setting until you confirm it, and it is never taken from your location, language or currency. It applies to new cases only.",
                "In a team folder, the case's context is shared with the other members. If the folder records a different one, Case tools ▸ Team folders offers “Use the team's context”; nothing changes until you choose it."
            ],
            notes: ["A change of context never changes the evidence, widens who may open the case or rewrites a document already issued. Each context is sealed in the audit trail and listed in What changed and the case log; erasing the case removes it.",
                    "Before an update that changes how the library is stored, the app keeps a copy of the library as it was in the “Before update” folder beside it; restore it in Settings ▸ Backup like any backup."],
            controls: ["Change…", "Confirm…", "Record the change", "Confirm context", "Use the team's context"],
            destination: .cases,
            keywords: ["context", "professional context", "profession", "assignment", "country", "jurisdiction", "court", "regulator", "procedure", "pack",
                       "general workflow", "international", "working country", "change context", "legacy case", "confirm context"]),
        // CS4 (owner 2026-12-10): country procedures — two pilots, the general workflow for everything else.
        HelpTopic(
            id: "task-case-procedure", kind: .task, title: "A case's procedure: the two pilot country procedures and the general workflow",
            summary: "A case follows a country procedure only where one exists for its country, assignment and — when needed — its state or nation. Two pilots exist: an Indian court-linked matter (lawyer, litigation) and an England-and-Wales investigation (investigator, policing or internal). Both are marked “Pilot — not yet reviewed by a practitioner” and list their public sources. Every other combination uses the general workflow, and the case says so: “General workflow — no country-specific procedure for <country> / <assignment>”. The app never applies a neighbouring country's rules or deadlines and never connects to a court or police system.",
            steps: [
                "When you make a case, the New case sheet shows the procedure that will apply under “How this case is worked”. For the United Kingdom it asks England, Wales, Scotland or Northern Ireland, because only England and Wales are covered.",
                "Under the case's name, the procedure line shows the procedure, its edition and what it changes — or the general workflow and why. Press “Procedure…” to open it: its rules are grouped as official requirements, office conventions and optional conveniences, each with its authority, effect and exceptions.",
                "In an Indian court-linked matter, add the CNR if the matter has one (it is checked for its usual 16-character shape only, never looked up), or the court case number, diary number and party names as given. Record each hearing and order with its date as written and where it is said. “Calculate reminder” works out a reminder a number of days after an order and shows how; it is never a deadline. Correct a reminder with a reason. Only a person confirms a deadline, naming its authority.",
                "In an England-and-Wales investigation, press “Open a line of enquiry”, write the question and why it matters, and name who is responsible. Raise actions on it, allocate them, record what came back with “Return” (a partial return stays linked to its evidence request and shows what is still missing), and review each return with “Accept” or “Send back”. The enquiry stays open until its responsible person records a disposition; someone recording that person's decision made elsewhere gives its source. “Reopen enquiry” keeps the earlier disposition. The decision log lists every decision.",
                "If a case has obligations in other places, the procedure line says “Decision needed”: open “Procedure…” and choose how to proceed, with a reason. Until then the general workflow is used.",
                "If a procedure is out of date (past its review date) or does not cover the case, the general workflow is used and the reason is shown before you add anything; tick that you have read it to record your entry as general work.",
                "Changing the country or assignment with “Change…” first lists what the procedure change does: fields that appear or disappear, requirements, date rules and outputs. Records and documents already made stay as they were."
            ],
            notes: ["Choosing another app language changes the words only: the case's procedure, its records, dates and identifiers stay the same. Official terms such as CNR and “Line of enquiry” are kept as written.",
                    "Each record and date is in the case log and sealed in the audit trail. The case report and the conformance certificate print the same procedure line as the case.",
                    "The published list of covered countries and assignments is docs/localization/COUNTRY_WORKFLOW_COVERAGE.md, separate from the list of app languages."],
            controls: ["Procedure…", "Calculate reminder", "Confirm deadline", "Open a line of enquiry", "Raise action", "Return", "Accept", "Send back", "Record disposition", "Reopen enquiry", "Record the decision"],
            destination: .cases,
            keywords: ["procedure", "country procedure", "pack", "pilot", "general workflow", "India", "court", "CNR", "diary number", "hearing", "order", "reminder",
                       "deadline", "England", "Wales", "line of enquiry", "enquiry", "action", "return", "review", "disposition", "decision log", "cross-border", "jurisdiction"]),
        // CS5 (owner 2026-12-10): issuing a report — recipient, language, template and paper frozen into the file.
        HelpTopic(
            id: "task-issue-report", kind: .task, title: "Issuing a report: recipient, language, template and paper, and checking an issued file later",
            summary: "Before a report is drawn, the app asks who it is for, which language its own words are written in, which template it follows and which paper it is laid out on. The paper comes from the case — its country, then its country procedure — never from this Mac's region; choosing another paper needs a reason. These choices are written into the file and recorded with it, so changing the app's language, this Mac's region or the case's procedure later never changes a file already issued.",
            steps: [
                "In a case, choose “Case file report as PDF…” or “Case file report as Word…”. The “Issue this report” sheet opens with the recipient, the language, the template and the paper. Next to the paper it says where the default comes from.",
                "Choose the recipient and, if you like, their name. Choose the language of the report's own words: headings, labels, page numbers and the issue details. Quotations, names, case numbers and references stay exactly as written in your documents; a translated excerpt is marked as a translation and printed with its original.",
                "If you choose a paper other than the default (Letter for an Indian matter, for example), say why. The reason is printed in the issue details and recorded.",
                "Press “Preview…” to see the report exactly as it will be saved, then “Save…”. The file, its fingerprint (SHA-256) and the issue details are recorded in the case.",
                "To issue the same report in another language later, issue it again with the other language: it is a new recorded file that names the one it translates. The first file is never redrawn or changed, and still checks against its record.",
                "A report you received as evidence (an expert's or an auditor's) is kept as it came: its words, its headings and its file. The app does not redraw it; the reports the app writes are separate."
            ],
            notes: ["The country procedures' own documents are issued the same way: an Indian court-linked matter's chronology and dates schedule, and an England-and-Wales investigation's enquiry register and decision log.",
                    "Each profession's work product (a privilege review, a workplace outcome, a schedule of movements, an SIU referral report, a fact-check memo and its public copy, an archival transcription, a proof argument or progress report, a dispute packet) is saved in the case under its own record and issued the same way. Issuing the same saved work again in the same language and template returns the file already recorded.",
                    "On Professional Jobs each job now says what it must produce: “Ready to prepare …”, “Draft …”, “Needs reconciliation” while exceptions remain, “Reviewed …” only after the review is completed. A search job is finished by an answer within the case's documents or by a documented search with no result.",
                    "In this version the general case-file report's body is still written in English; its fixed frame (issue details, page numbers) and the new profession and procedure documents use the chosen language. Translations are machine drafts until a native professional reviews them."],
            controls: ["Case file report as PDF…", "Case file report as Word…", "Preview…", "Save…"],
            destination: .cases,
            keywords: ["issue", "report", "export", "language", "paper", "A4", "Letter", "recipient", "template", "translation", "verify", "receipt",
                       "fingerprint", "received report", "ready to prepare", "draft", "needs reconciliation", "reviewed", "work product"]),
        // CS5b (owner 2026-12-11): each profession's working record on screen, and the procedure panel's documents.
        HelpTopic(
            id: "task-profession-work", kind: .task, title: "Your profession's working record in a case: prepare it, decide it, issue it",
            summary: "Each profession has one working record per case, saved with the case: a lawyer's privilege review, an HR workplace process, a forensic accountant's tracing schedule, an SIU referral file, a journalist's story fact-check, a researcher's archival sources, a genealogist's research question and proof, and a person's own file for a dispute. An investigator works in the case's procedure panel. The record says what still holds it open; a reviewer records the decision; the finished document is issued through the same dialog as every report.",
            steps: [
                "Open it from the case's “Your outputs” row (in Found in the documents and in Log & exports), from the job's card on Professional Jobs (“Open the case's work”), or from your studio's header. A draft from the studio opens as the case's record, keeping what it holds.",
                "Lawyer: the queue on the left, the document's excerpt beside its classification, reason and “Flag for further review”; withhold a recipient or an attachment, check the outgoing redacted copy, then “Save and next”. The review scheme comes from the case's country.",
                "HR: each allegation keeps its own outcome and reasons, and is decided only after it was put to the respondent. Record the report recipient, the hearing decision and the appeal review as separate events with different people; a decision recorded by someone else needs the evidence of their authority.",
                "Forensic accountant: each exception row (a bare dollar sign, an unstated currency, an unpaired movement) offers “Open source”, “Pair with…”, “Reversal of…” and the currency the source states; the totals by currency are recalculated, and a review of the earlier figures no longer applies.",
                "Insurance SIU: record where the referral came from, then each search by its kind — local claim records, a supplied external report, or an external search under a named authority. An unexplained prior claim is an indicator for review, not a finding. Closing the SIU investigation leaves the claim's own status as the claims system records it.",
                "Journalist: choose a reply to see the paragraphs it affects, each claim with its own state. The internal memo names the sources; the public copy is issued only after the editor's approval and is refused if it would name a protected source.",
                "Researcher: record each archival source with its shelf mark and folio, the transcription beside your interpretation, uncertain readings and the citation. Genealogist: “Log the search” — a search that found nothing is logged with what it covered; raise an outstanding search from a candidate, an event or a source; an unresolved parentage conflict keeps the report a progress report.",
                "Your own file: what you asked for, “Record what I sent”, “They acknowledged it” (their reference and promised reply date put it in waiting), their status, and what actually happened for you. Only the ticked papers go into a packet you share.",
                "Press “Save”, then record the decision under “Decisions” (approve, return for revision, refuse) with its reason, and “Issue…” as Word or PDF."
            ],
            notes: ["Saving needs work rights on the case, recording a decision needs review rights and issuing needs export rights.",
                    "The job's line on Professional Jobs reads this record: Draft, “Needs: …” while a step is open, “Needs reconciliation” while a schedule has exceptions, Blocked when it was returned, and “Reviewed … by …” only after an approval with nothing left open.",
                    "In the procedure panel, an England-and-Wales enquiry can be opened from a contradiction of the case (both accounts fill the question), an action can “Request a record” (an existing request, or a new one with its expected items), and “Documents of this procedure” issues the pack's documents with Issue…. Withdrawing a record or reopening an enquiry asks for your reason.",
                    "These screens were drawn and checked off-screen; they have not yet been walked by a person with VoiceOver or reviewed by practitioners. Translations are machine drafts."],
            controls: ["Open the case's work", "Save and next", "Record event", "Pair with…", "Reversal of…", "Log the search", "Record what I sent", "They acknowledged it",
                       "Record decision", "Issue…", "Request a record", "Documents of this procedure"],
            destination: .cases,
            keywords: ["privilege review", "workplace", "allegation", "hearing", "appeal", "tracing schedule", "exception", "pairing", "reversal", "currency", "SIU", "referral",
                       "indicator", "fact-check", "reply", "public copy", "archival", "folio", "shelf mark", "transcription", "genealogy", "research log", "no result",
                       "outstanding search", "dispute", "refund", "acknowledgment", "packet", "enquiry", "contradiction", "request", "withdraw", "reopen"]),
        interfaceLanguageTopic,
        HelpTopic(
            id: "task-workflow-templates", kind: .task, title: "Templates: save a case's way of working and use it again",
            summary: "A template is a way of working without any case in it: the plan's wording, the questions, the tasks with who does them (as a role such as Reviewer) and how many days after the case starts each is due, the automation setting, the map layout and the saved views. Save one from a case, use it for a new case or on an existing one, and keep improving it — every save is a new version and the earlier ones stay.",
            steps: [
                "In Case tools ▸ Way of working press “Save as a template…”, give it a name and choose “Save template”. People's names, document names, quotes, email addresses, amounts and dates are left out and replaced by placeholders such as [person]; the sheet says what was left out. Documents and evidence are never copied.",
                "For a new case, choose your template under “What it is about” in the New case sheet: your templates are listed under “Your templates”, beside the built-in ones. The case records which template and version it started from.",
                "On an existing case, press “Use a template…”, choose one and “Apply to this case”. Only what the case does not have yet is added — nothing is overwritten or added twice — and you are told what was added and what was left as it was. Due dates are counted from today or from the day the case was opened, and proposed for you to confirm.",
                "“Manage templates…” (also ⌘K ▸ Manage templates) lists your templates with their versions. “Edit…” saves the next version, “Duplicate” makes a copy, “Withdraw…” stops offering one (with your reason; “Bring back” undoes it), “Compare with the shown one” says what changed between two versions, and “Copy to my templates” makes your own copy of a built-in one.",
                "“Export a template…” writes a file with the template, its version and a checksum, and keeps a receipt. “Import a template…” checks a file first: one that was changed after it was exported, has fields a template does not have, or carries a person's name known in this library, an email address, a document name, a quoted passage or a record number is refused."
            ],
            notes: ["A template is not part of any case: erasing a case leaves your templates (they hold nothing of it); erasing all data removes them. Each version, each withdrawal and each use of a template by a case is sealed in the audit trail.",
                    "A template's due dates are days after the case starts, and its tasks name roles, never people: when you use it, the case's owner does the owner's tasks, its reviewer the reviewer's, and you the rest."],
            controls: ["Save as a template…", "Use a template…", "Manage templates…", "Save template", "Apply to this case", "Edit…", "Duplicate", "Withdraw…", "Bring back",
                       "Compare with the shown one", "Copy to my templates", "Import…", "Export…"],
            destination: .cases,
            keywords: ["template", "templates", "playbook", "workflow", "save as template", "reuse", "version", "versions", "export", "import", "share template", "withdraw template", "compare"]),
        HelpTopic(
            id: "task-case-readiness", kind: .task, title: "Readiness: the state of a case's work, without a percentage",
            summary: "“Readiness” in the case map's header counts the case's recorded work states: questions unresolved, being investigated, answered with a recorded basis or needing review; documents read, partly read or not read; reviews pending, deferred, reopened or decided; requests by status; findings draft, outdated, reviewed or approved; tasks overdue, outstanding, completed or not applicable with a reason. “Needs attention” lists what is open.",
            steps: [
                "Choose “Readiness” in the case map's header. Each line counts items in one state; “Show” selects the first of them on the map.",
                "A decided question moves back to “needs review” when its basis is missing, contrary evidence was recorded after the decision, or a source behind it changed."
            ],
            notes: ["There is no completion percentage and no verdict. A bigger map is not a more finished case, ten citations of one source are not ten sources, and a count of supporting and opposing links decides nothing. The case's stage and approvals stay where you recorded them."],
            controls: ["Readiness", "Show"],
            destination: .cases,
            keywords: ["readiness", "maturity", "progress", "complete", "done", "outstanding", "overdue", "needs attention", "work states"]),
        HelpTopic(
            id: "task-case-map-export", kind: .task, title: "Export the case map with its sources",
            summary: "“Export” in the case map's footer releases what the view shows — the items and links, the selection, the legend, the case, the moment or recorded state, the scope and every source — through the same checks as every case export. A picture alone cannot be traced to its sources, so a map export always comes with a relationship and evidence table.",
            steps: [
                "Choose “Export” in the case map's footer: “Export map as PDF (with its relationship table)…”, “Export map as PNG and the table as CSV…” (two files: the image, then its table) or “Export the relationship table (CSV)…”. “Copy the relationship table” and “Print the relationship table” release the table's text.",
                "The table has one row per link — from, relationship, to, why the link exists, who asserted it, its state and its sources — and one row per item with its state and sources.",
                "Before anything leaves, every cited source is checked against the case's export policy as it is now (a source taken out of the case or labelled privileged refuses the export), protected source identities are removed, and the case's legal holds are stated as they are now. The release is recorded in the case log with the digest of what left."
            ],
            notes: ["Exporting while a recorded state is open says which recorded state it depicts and that it is not the case as it is now; today's restrictions apply to it. There is no screenshot or copy command on the map itself: use Export."],
            controls: ["Export", "Export map as PDF (with its relationship table)…", "Export map as PNG and the table as CSV…", "Export the relationship table (CSV)…",
                       "Copy the relationship table", "Print the relationship table"],
            destination: .cases,
            keywords: ["export", "map export", "pdf", "png", "csv", "relationship table", "print", "copy", "sources", "historical export"]),
        HelpTopic(
            id: "task-case-map-first-use", kind: .task, title: "First use of the case map: items, links, review state and what changed",
            summary: "Four things to know before you start. An item is one of the case's own records — a question, a document, a statement, an event, a contradiction, a request, a report item or your note. A link says how two items relate and why: the record it comes from, or the reason you gave. A review state says what a person decided, which is separate from what the documents say. “What changed” lists this case's changes since you last marked them as seen; seeing a change is not reviewing it.",
            steps: [
                "Start with the header: the question the case is to answer, what the app could read, and the counts. Choose a count to see exactly those items in the list.",
                "Choose an item on the map or in the list. The inspector shows its sources (“Open source” opens each one), its state, its review history and the actions the case already has for it.",
                "Read a link before you rely on it: its line style and arrow say its type, and the inspector says who asserted it — you, a rule, or the AI reading (a proposal checked against the documents, never a decision).",
                "Review states: “Not reviewed yet”, “Pending review”, “Deferred” and “Reopened — a source changed” wait for you (“Waiting for me” keeps only those). “Confirmed”, “Dismissed”, “Accepted on review” and “Rejected on review” are decisions someone recorded.",
                "When you come back, choose “What changed”. New items appear beside what they link to; nothing you placed moves. “Mark as seen” only moves your seen position.",
                "The legend (“Legend” at the foot of the map) explains every icon, line and state at any time; Help ▸ Case Map Keyboard Shortcuts lists the keys; Help ▸ Replay the Case Map Tutorial walks a sample case step by step."
            ],
            notes: ["Empty, failed and incomplete are different: “Nothing to map yet” names the next thing to do; “Incomplete” names the part that could not be read; a failed read says so and shows nothing as if it were the case."],
            controls: ["Open source", "Waiting for me", "What changed", "Mark as seen", "Legend"],
            destination: .cases,
            keywords: ["first use", "introduction", "nodes", "items", "links", "edges", "review state", "what changed", "beginner", "start"]),
        HelpTopic(
            id: "task-case-map-keyboard", kind: .task, title: "Case map keyboard shortcuts and the list path",
            summary: "Everything the map does can be done from the list with the keyboard: the list, the header, the view strip, the inspector and the footer are the same in both. Choose “List” in the strip (or use VoiceOver), then select with the arrow keys.",
            steps: CaseMapKeyboard.lines,
            notes: ["The map path and the list path run the same commands: " + CaseMapCommand.allCases.map { c in
                "\(c.rawValue) — \(c.listSurface)" + (c.shortcut.map { " (\($0))" } ?? "") }.joined(separator: "; ") + "."],
            controls: ["Previous view", "Next view", "Back", "Show details", "Zoom in", "Zoom out", "Undo", "Return to current"],
            destination: .cases,
            keywords: ["keyboard", "shortcuts", "keys", "voiceover", "accessibility", "list", "table", "tab", "arrow"]),
        HelpTopic(
            id: "task-case-found-names", kind: .task, title: "Names found in the documents: candidates, “Not a name”, and files not read",
            summary: "The map draws a few names read from the case's documents as faded cards. Each is a candidate — never a confirmed person or organisation — until you add it to the case. Words that are plainly not names (a bank transfer, a bill, an invoice, a month) are set aside and counted, not drawn; anything else the reader took for a name you can mark “Not a name”.",
            steps: [
                "Select a faded card (“Found in documents”). Its details say it is a candidate; “Add to the case” makes it a person of the case, recorded in the case log.",
                "If it is not a name at all, choose “Not a name” (on the card's bar, in its details, in the list's menu, or the VoiceOver action). It is recorded with who and when and is no longer drawn; the documents and what was read from them are unchanged.",
                "“Words marked not a name” under the map's notes lists them; “Show again” draws one again (the marking stays in the case record).",
                "After “Add documents…”, the case's notice keeps the counts (documents added, not read). “Which files, and why…” beside it lists each file not read, not taken in or already decided, with its reason.",
            ],
            notes: ["The filter is cautious: a name with one word that is not a transaction, document or calendar word is kept (“City Bank”, “Bill Evans”). A first name alone that is also a month or an ordinary word (“May”, “Bill”) is set aside; add it by hand if it is a person."],
            controls: ["Not a name", "Add to the case", "Which files, and why…"],
            destination: .cases,
            keywords: ["found names", "candidate", "not a name", "entity", "bank transfer", "unreadable", "not read", "which files"]),
        HelpTopic(
            id: "task-case-map-tutorial", kind: .task, title: "The case map tutorial: question to report in the sample case",
            summary: "Help ▸ Replay the Case Map Tutorial opens the isolated sample case and walks one real workflow on the map, one step at a time: the question, a document, a passage, a review, a request, new evidence, the revised view and the report. Nothing moves on its own: Back and Next are yours, and you can work at any step.",
            steps: HelpTutorial.caseMapSteps.map { "\($0.title): \($0.instruction)" },
            controls: Array(Set(HelpTutorial.caseMapSteps.flatMap(\.controls))).sorted(),
            destination: .cases,
            keywords: ["tutorial", "sample", "walkthrough", "learn", "case map", "practice"]),
        HelpTopic(
            id: "task-case-search", kind: .task, title: "Search case evidence: search this case's documents, with what was and was not searched",
            summary: "A word-for-word search of one case's documents only — never the rest of the archive. It lists every matching document (in pages), shows each match in its passage with the rules it met, counts documents, occurrences and passages separately, and says exactly what it searched and what it could not. It finds words; it does not decide what they mean, and no AI is involved.",
            steps: [
                "Open a case and choose “Search case evidence” in its top bar (on the case map: “Search this case” ▸ “Search case evidence”; “Find on this map” only finds items on the map).",
                "Build the search with rules: choose “All of these”, “At least one of these” or “None of these” for a group, “Add rule” for words, a word starting with, exact characters, near each other, a person or organisation, the document type, the file name, a tag or a date, and “Add group” for a group inside it. “Use these rules” writes them as search text. Or type the search text yourself: operators in capitals — AND, OR, NOT, NEAR/5 — brackets, \"a phrase\", invoic*, -draft, person:\"Jane Doe\", type:email, file:report, tag:contract, exact:\"A-17/B\".",
                "Dates say which date they mean: modified- (the file's modified date), stated- (the date the document states, such as an email's Date) or event- (an event in its text), then before, on or after — stated-on:2024-03, modified-before:2024-01-31, event-after:2023. Before and after leave out the day, month or year you name. A plain before: or after: is not taken as it stands; choose which date.",
                "Read “What will be searched” before you run: it is the search exactly as it will run, with its grouping. If the search cannot be read, it is not run; where possible a repaired search is offered — “Use the repaired query” puts it in the text field, and it still runs only when you choose “Search”. It says when the repair searches more broadly.",
                "Results: every matching document, page by page (“Previous page”, “Next page”), in name order. Each shows the passages with the words marked, which rules it met (and which words it lacks, as asked), and whether a match runs across two passages. From a match: “Open source”, “Add to chronology…” or “Select for report” — the passage goes into the case with its citation, checked against the document.",
                "“What was searched” lists the case's documents searched in full, searched in part (and why), not searched (could not be read, no text, beyond a limit of the run) and excluded from the case, and the passages you set aside. No match means no match in what was searched — nothing more.",
                "“Save search…” keeps the search in this case's encrypted records as a live search (it runs again on the case's documents as they are then) or as a frozen result (this result as it is). For a live search, “Check for new matches” lists what is new since you last looked, and “Mark as seen” starts counting from now. It never adds a document to the case.",
                "Amounts: amount:>=50000 finds an amount written with a currency (₹, Rs, INR, $, USD, €, £ …) of at least 50,000 in any currency; amount:INR>=50000 only in rupees; amount:1000..5000 a range; currency:USD any amount in dollars. A bare number is not an amount, amounts in words or lakh/crore are not read, and currencies are never converted. In the rules, choose “Amount (with currency)”.",
                "The same search also reads the case's own records — questions, chronology entries and notes, report points with their qualifications, tasks and actions, people, requests, contradictions, hypotheses and money movements — under “Case records”. It lists how many of each were searched and names the kinds of case data it does not read. Clauses about a file (its name, tag or dates) do not apply to a record.",
                "Above the counts, the scope lists the mother case, that no other case is read, what each date clause means and the limits of the run. Each result says what kind of match it is — exact text, a value the reader extracted (a recorded mention is not a verified identity) or a recorded field — where it sits (an attachment of, a member of), and its exact characters in the searched text. Documents with the same text are counted as repeated copies.",
                "While a search runs it shows how many documents it has searched. Cancel or a time limit leaves an incomplete result that says so; “Continue” searches the rest, and is refused if the case's documents were read again meanwhile. For a live saved search, tick “Re-run when the case changes”: it runs again when you open Search after the case's documents change and tells you once about new matches, with the version each was read from."
            ],
            notes: ["Matching: letter case and accents are ignored unless you tick “Match case” or “Match accents”; ligatures and full-width letters match their plain letters. A word is matched whole (invoice does not find invoices; invoic* does). Punctuation between the words of a phrase is ignored; exact: keeps it. Word endings, approximate and meaning-based matching are off. A run stops at its time limit or document limit and lists what it did not reach. The archive's Search (sidebar) is a separate, archive-wide search and works as before."],
            controls: ["Search case evidence", "Find on this map", "Search this case", "Add rule", "Add group", "Use these rules", "Search", "Use the repaired query",
                       "Match case", "Match accents", "Previous page", "Next page", "Open source", "Add to chronology…", "Select for report", "Save search…",
                       "Check for new matches", "Mark as seen", "Re-run when the case changes"],
            destination: .cases,
            keywords: ["amount", "currency", "money", "records", "resume", "continue", "progress", "copies", "attachment", "search", "find", "query", "boolean", "and", "or", "not", "near", "phrase", "exact", "wildcard", "date", "saved search", "receipt", "coverage", "not searched", "case search"]),
        HelpTopic(
            id: "concept-case-reasoning-time", kind: .concept, title: "Disagreement, alternatives and time in a case",
            summary: "How the case keeps who said what, how each piece of evidence relates to a question, how two accounts are compared, and when things happened — kept apart from when the case learned of them.",
            steps: [
                "Who said what: a statement is attributed to a speaker only when the words themselves say so (a speaker with “said”, “stated”, “denied” and the like, or “According to …”), or when you record the attribution with your reason. A name that only appears near the words is never made the speaker. Each attribution says whether it is firsthand, reported (and from whom) or not stated, and the time it applies to.",
                "Each evidence row of a question is one of: supports, challenges, mentions, qualifies (limits or conditions it) or linked with relevance not assessed. Only a verified supporting row counts as documentary support; a linked document is not support. Challenging and qualifying rows are kept beside the support as contrary material.",
                "Comparing two accounts shows both quoted passages with the words around them, the values, units and dates each states and the version each was read from. Notes beside the pair point out a denial, a quoted speaker, different definitions, different dates, different currencies or a correction — possible differences to check, never a decision.",
                "A contradiction can be confirmed, explained (a real difference, with the explanation), unresolved (examined, cannot be settled on the case material), dismissed with a reason, or deferred. Every decision is kept. An item the check no longer finds stays listed with its last decision. A new version of a document reopens an item only if the words it was decided on are no longer there.",
                "A follow-up raised from a contradiction is an action with the exact question, the result needed and both accounts as quoted. Its outcome may be that it supports one account, explains both, is inconclusive or could not be obtained.",
                "Copies and reports that share most of their wording are counted as one origin until you review them as independent. How many origins there are says nothing about whether any of them is true.",
                "Times have kinds — when it happened, was created, signed, collected, received, imported, assigned, done, submitted, reviewed, corrected or superseded — and a date keeps its precision, range or bound, time zone and wording. Where sources give different times, your interpretation is recorded with its reason and the times you chose between; they are kept as they were.",
                "The chronology in the report notes which entries cannot be put in order from their dates (for example two entries on the same day) and the time zone assumed for dates without one. The order of a list is not evidence of sequence."
            ],
            notes: ["Competing explanations are listed in the order they were recorded, with what is cited for and against each; nothing is counted, ranked or voted. In the hypothesis matrix a hypothesis is not shown as leading while its unrated cells could still change the result.",
                    "Each action keeps the name it was recorded under, this Mac's signed-in account (not an identity check), anyone reported as having done the work and the app part that did it automatically, and its place in this device's own recording order. Clock times are this Mac's clock and are not verified.",
                    "The integrity check is tamper-evident, not tamper-proof: it shows whether sealed records changed since they were sealed, using a key kept in this Mac's Keychain. It cannot show that what was recorded is true. A recorded state of the case map opened today withholds sources no longer in the case."],
            controls: [],
            destination: .cases,
            keywords: ["attribution", "speaker", "firsthand", "reported", "qualifies", "contrary", "contradiction", "explained", "unresolved", "follow-up", "inconclusive",
                       "copies", "derivative", "independent", "origin", "alternative", "hypothesis", "time", "date", "precision", "range", "time zone", "chronology",
                       "order", "interpretation", "audit", "tamper-evident", "device"]),
        HelpTopic(
            id: "concept-case-change-people", kind: .concept, title: "What changed, what rests on it, and the people in a case",
            summary: "How a change travels to the work that depends on it, how your own review of changes is kept apart from seeing them, and how people, their roles, profiles, statements and work histories are recorded without merging or blaming anyone.",
            steps: [
                "Each change in What changed has a kind — new material, an amendment or correction, the case's scope, a same-person decision, a link, an assignment or role, a review, access or the team, work, or an output. Moving cards, saved views and your briefs are presentation, not changes, and never appear there.",
                "“What rests on it” follows only real dependencies — evidence that supports, challenges or qualifies a question, records derived from a document or a report, results received for a request, work that depends on other work, items selected for the report and recorded derivations — to any depth, with the path that makes each item depend. A mention, a person a statement is attributed to, a same-person pairing, a money party, a time order or a placement is not followed: being next to something is not depending on it. Decisions stay as recorded; nothing is reversed.",
                "A summary, comparison, finding or output can record exactly what it was derived from. When one of those inputs changes, the item says which input changed and how — a newer source version, a changed review, changed wording, or an input that left the case.",
                "“Mark as seen” moves your own seen position only; it does not review or accept anything. A change that needs a look stays an obligation until someone acknowledges it with a note saying what they checked. Each person has their own seen position.",
                "A generated draft never replaces reviewed text. It is added as a new, unaccepted version beside the accepted one, and only if, at the moment it arrives, nobody wrote a newer version, the case's material is what it was produced from, the policy is unchanged, the person who asked is still on the team and the case is open. Otherwise it is refused and the refusal is kept. A person accepts a draft.",
                "Material or a result that arrives after a case is closed is queued, not added and not dropped. It can be declined with a reason, or admitted once the case has been reopened (reopening is its own recorded decision).",
                "A person is one record with every role they hold — witness, source of information, account holder, investigator, and so on — each with its context and period. “Subject” means the inquiry concerns them; no role implies wrongdoing. Adding someone already in the case through the same person in the documents adds a role instead of a second record.",
                "Every profile line says where it comes from: a cited source, who supplied it, your note, or unsourced. Notes on the old person card are shown as unsourced. A place a person was seen is always a past observation with its time, precision, basis and age — the app never shows where someone is now.",
                "An interview can hold its individual questions and responses with the recording time or transcript location. Once the statement is confirmed, a response changes only by a recorded correction: an addendum with the reason, and a new item that corrects the old one, which stays as it was confirmed.",
                "Two records that may be the same person are compared by a versioned rule that lists every reason they match or stay separate. A same name alone is never more than a weak candidate; nothing is merged — only your recorded same-person or different-people decision counts.",
                "Work is assigned to a named person; reassignment and handover on leaving the team keep who did what. Each person's work history lists assignments, work recorded, work reported as theirs, results submitted and reviews, each opening its record on the map. Capabilities are only those declared, and choosing who can take work lists every reason for and against, alphabetically — there are no scores."
            ],
            notes: ["Names here are names recorded on this Mac, not signed-in accounts: binding work to authenticated team accounts needs the team setup that is not part of this version.",
                    "A restricted profile withholds its attributes, observations and statement items from the profile and statement history and says how many were withheld; per-viewer restrictions for search, the map and exports need team accounts and are not part of this version.",
                    "Impact notifications are written again from the case's records when needed, so an interrupted run neither loses nor repeats them."],
            controls: ["Mark as seen", "What rests on it", "Show what changed…"],
            destination: .cases,
            keywords: ["change", "changed", "impact", "depends", "dependency", "stale", "derived", "seen", "acknowledge", "review", "refresh", "draft", "proposal",
                       "late", "closed", "reopen", "person", "people", "role", "witness", "source", "account holder", "investigator", "profile", "unsourced",
                       "location", "whereabouts", "interview", "question", "response", "correction", "same person", "match", "assignment", "reassign",
                       "work history", "capability", "conflict", "team", "restricted"]),
        HelpTopic(
            id: "task-case-money-entry", kind: .task, title: "Enter a case's money without AI: import a bank statement, choose each kind, change a kind",
            summary: "The money panel (Case tools ▸ Money) takes a bank statement file whole, or one amount at a time. Every amount has a kind you can see and change; entries with no kind are counted as not counted, never silently left out.",
            steps: [
                "Case tools ▸ Money ▸ “Import bank statement…”: choose a CSV or tab-separated file whose header names a date column and debit/credit columns.",
                "Choose the account (or type a new account's number and bank), confirm the statement period (it is proposed from the rows' first and last days) and type the currency. Balances are optional.",
                "The preview lists every row: its day, description, reference, the amount as read (or “not read” when it cannot be read without guessing — kept as written, in no figure) and the kind the rules give it (a debit is a payment or a fee, a credit a receipt, refund or reversal). Change a row's kind beside it if it is wrong. A refused row says why: no amount, both a debit and a credit, a balance or total line, no date, a day that is not a calendar day, or a day outside the period.",
                "“Import all rows” records the account, the statement and every row together, or nothing when any row is refused. The receipt says how many rows were imported and refused, and why.",
                "When the file is a document of the case (the same bytes), the statement is tied to it. Otherwise it is recorded as supplied, with the file's name, who supplied it and its SHA-256.",
                "A statement that is already in the case as a PDF, a scan or a Word file: “From a case document…” and choose it. The text the app read from it goes through the same preview (columns set apart by spaces are read as columns), and the statement is tied to that document.",
                "By hand: choose the kind first (there is no default), type the amount as written, and optionally its day, reference, payer and payee. “Source document (optional)” ties it to a case document, with the page or place in it; then “Record money…”.",
                "“Change kind…” on any record changes its kind with your reason. An entry that had no kind is classified, its before and after kept; a classified record is replaced by a revision of the new kind and the original stays, out of every figure. The figures follow the new kind.",
                "Above the records, “N entries not counted: choose a kind” counts what the figures leave out."
            ],
            notes: ["The case check (“Find contradictions”) compares what a document says about payments with these records, so entering a statement also lets the rules raise a witness's account that the records do not match."],
            controls: ["Case tools", "Import bank statement…", "From a case document…", "Import all rows", "Record money…", "Source document (optional)", "Change kind…", "Record the new kind", "Find contradictions"],
            destination: .cases,
            keywords: ["money", "bank statement", "import", "csv", "statement", "kind", "classify", "reclassify", "unclassified", "not counted", "payment", "refund",
                       "receipt", "transfer", "source document", "page", "receipt", "ai off"]),
        HelpTopic(
            id: "concept-case-money-history", kind: .concept, title: "Money in a case, and earlier cases",
            summary: "How accounts, who holds them, statements and money records are kept exact and counted once, which figures the app shows and what it never concludes — and how another case can be compared or reviewed without its material leaking or being changed.",
            steps: [
                "An account is recorded once, with its number as written. Who holds, signs for, owns or controls it is a separate, dated record that says where it comes from. Holding or controlling an account does not by itself mean authorising a payment from it, or being liable for one.",
                "Every money record keeps the amount exactly as written, its exact value and how it was read: “2.5 lakh” is read as 2.5 × 1,00,000 and the basis is shown; “Rupees fifty thousand only” is read from the words. An amount the app cannot read without guessing stays unreadable and is in no figure. A bare “$” is never assumed to be US dollars.",
                "Only a classified movement — a payment, receipt, transfer, refund, reversal or fee — enters a figure. An invoice, claim, balance, reserve, quotation, allegation, estimate or asset is a mention of money and is never added to paid or lost. A classified record changes only by an amendment (“Change kind…” records one with your reason); the original stays, inspectable, and leaves the figures. Entries not yet classified are counted on the money panel as not counted.",
                "One real payment recorded on a statement, in its copy and in a report is one transaction, every record kept. The same reference is the same payment; different references or days are different payments. Records that look alike but lack a day or reference are counted once and flagged, with what the figure would be if they were separate, until you confirm or split them.",
                "Gross paid, received, returned, fees, outstanding (invoices not settled) and disputed are separate figures, each opening the records it is made of. Net outflow is gross paid plus fees less returned; it is arithmetic, not a finding that anything was lost. A payment by a party that had received the money earlier is an onward hop, and a transfer between one holder's accounts is internal: both are shown, neither is added again. Parties are matched through the accounts' recorded holders.",
                "A statement reconciles only when its balances are recorded, every record of the account in its period is on it, and opening plus money in less money out equals the closing balance. Otherwise it says what is missing. Gaps between statements and months no statement covers become one proposed request each, however many copies of a statement there are.",
                "Currencies are never added together. A conversion needs a recorded rate with its source, date and method, is shown beside the original figures, and says it is partial when a currency has no rate.",
                "Other cases can be looked at only through the case's history set: each other case, collection or configured external source is added with a purpose and a scope. What an AI remembers is not a source. Identifiers you choose (account numbers, references, phones, emails) are looked for in other cases as whole tokens; a pattern or a same-name match is only a candidate.",
                "A reference to another case's record names that case, the record and whether it follows the record or is pinned to a recorded state. It keeps no copy: it is read again each time under today's access, and becomes unavailable when access is withdrawn, the case is erased or its source is labelled privileged. A link from this case's map to another case's record is still refused.",
                "A review case examines another investigation's records, actions and decisions and keeps its own findings, chronology and authorship. Reviewing never changes the original case. A pinned reference shows only what the other case had recorded then; later material is not shown as known. Each finding traces to the original record and its decision, and the original lists the reviews that refer to it.",
                "Comparing two cases shows shared exact identifiers, names that appear in both (candidates only), when their money records fall and what kinds they are, and the limits of the comparison. It records nothing: similarity is not a common cause and a same name is not the same person."
            ],
            notes: [CaseCrossCaseAccess.scopeNote,
                    "Statement rows are read from a table whose header names a date and a debit/credit column; only days written as yyyy-mm-dd become days, any other date stays as written.",
                    "Fund flow sets aside an amount whose own words say it is an invoice total, a balance or an estimate, and leaves a negative-only amount unassigned; it can only see the words the extractor kept.",
                    "Who may see another case is decided on this Mac by whoever adds it to the history set; per-person access for teams is not part of this version."],
            controls: [],
            destination: .cases,
            keywords: ["money", "account", "holder", "signatory", "owner", "beneficial owner", "control", "statement", "reconcile", "transaction", "duplicate",
                       "same payment", "split", "confirm", "refund", "reversal", "fee", "outstanding", "disputed", "net", "loss", "currency", "conversion",
                       "exchange rate", "lakh", "crore", "words", "amendment", "gap", "missing statement", "prior case", "history", "review", "cross-case",
                       "reference", "overlap", "identifier", "pattern", "compare", "privileged", "known at the time"]),
        HelpTopic(
            id: "concept-case-actions-automation", kind: .concept, title: "Actions, results and case automation",
            summary: "How work in a case is planned, assigned, done, reviewed and reopened — and what the case's automation may do by itself, within its policy and budgets, without ever being permission to send anything to an AI.",
            steps: [
                "An action belongs to the case and says what it is for: its type (an interview, a reconciliation, an identity check…), the question or point it serves, its parent action, what started it (the records and the exact document versions), the result expected, who does it, who helps and who reviews. A task with none of that is listed as untraceable.",
                "Templates give an editable draft for each kind of work. A template's “in 14 days” is a proposed target, never a deadline. A date you set says what it is: your own target, a reminder, or an external deadline — which needs the notice, rule or order that sets it — with its time zone. Applying a case template twice adds nothing the second time.",
                "Work moves through assigned, in progress, waiting and blocked (each with a reason, and for waiting or blocked what would unblock it), and ends completed, cancelled or superseded by another action that is named. An action that waits for other work cannot be completed until that work is finished. Completing work never answers its question: the question keeps its own decision.",
                "Routing picks an owner by rule and says why: the designated person, otherwise an eligible person with the least open work (alphabetical on a tie), otherwise — in a case with no team — the case owner. Nobody eligible means the action goes to the unassigned list with what to do. An assignment you make yourself is kept until you release it, or until the person leaves the team, has a conflict recorded or is unavailable. Changes to several actions at once report a result for each.",
                "A result names what was examined and says whether the work succeeded, partly succeeded, was unsuccessful or was inconclusive. It is returned to every question and point the action serves and to its parent. A review accepts or returns one exact revision; a new revision after acceptance needs review again. Results are never edited — a new revision is recorded.",
                "A parent action shows how many children are blocked, waiting, unassigned, unresolved or waiting for review, and each child's outcome as recorded — nothing is averaged. Optional children never hold the parent; it closes when every required child is finished or has a recorded exception.",
                "Working alone, you hold every role and your review of your own work is recorded as self-review. If the case's policy requires independent review, that stays shown as unmet until another reviewer is recorded.",
                "When a document that finished work examined gets a newer version, one proposal appears to reopen the work, supersede it with new work, or dismiss it with a reason. The same unchanged issue is never proposed twice.",
                "Case automation has three modes: Manual (nothing runs by itself; queued work waits), Suggestions (rules propose actions you accept) and Configured execution (allowed rules create and route actions). The mode is not AI permission: changing either one never changes the other. Each policy is a new version; every automatic run records its recipe and policy versions, the document versions it used and what it was allowed to do.",
                "Automatic work is queued with the change that caused it and survives a crash: an interrupted run is resumed and finds what it already made. The same work is never created twice for an unchanged reason, cosmetic changes (layout, views) start nothing, and work caused by automation needs a genuinely new condition. Budgets limit new actions, compute, AI spending and external requests; a budget stop leaves the work held with the reason, to resume.",
                "Just before acting, automation checks again that the case is open, the person who started it is still on the team, its documents are still the current versions, no one's data was erased since, the policy still allows it and — for anything that would send content to an AI — that the case's AI permission is in force. Otherwise the work is refused with the reason. Failed work says whether retrying can help; you can retry or cancel it.",
                "Letters, emails and disclosures go only to recipients you configured for that channel, and the same message is prepared once. A hand-over whose outcome is unknown must be confirmed (sent or not) before it can be handed over again. Assigning an interview never contacts the witness. Undoing an automatic run cancels what nobody has worked on yet and keeps the record; work a person did and anything handed over stay, and the undo record says so."
            ],
            notes: ["Team members are names recorded on this Mac, not signed-in accounts; routing between separate people's devices needs the team service, which this version does not have.",
                    "Nothing here uses AI: rules and recipes are deterministic and work with AI off."],
            controls: [],
            destination: .cases,
            keywords: ["action", "task", "child action", "mother case", "template", "target", "deadline", "reminder", "external deadline", "assign", "routing",
                       "unassigned", "reassign", "delegate", "defer", "bulk", "waiting", "blocked", "superseded", "result", "revision", "review", "self-review",
                       "solo", "parent", "rollup", "exception", "reopen", "automation", "policy", "manual", "suggestions", "execute", "outbox", "budget",
                       "retry", "cancel", "recipient", "disclosure", "undo", "compensation"]),
        HelpTopic(
            id: "task-your-work", kind: .task, title: "Your work: choose your profession and what your cases are about",
            summary: "One choice of profession (your work) and one of subject (what a case is about) sets the app to the way you work: your own word for a case, your everyday tools first, your usual outputs, and how each new case starts.",
            steps: [
                "Open Settings ▸ Your work (or the introduction's first step, or the “Your work” label at the top of the sidebar).",
                "Pick the profession closest to your work — investigator, lawyer, journalist, researcher, insurance investigator, forensic accountant, compliance or HR, genealogist, or someone sorting out their own matter. It picks its usual subject; choose another under “What it is about” if your cases are different.",
                "A new case then starts with that subject's plan, tasks with due dates and starter issues (you can choose another subject in New case…), and works under your profession: its everyday tools are listed first in Case tools, and “Auto-fill this case” does that profession's own steps too (a lawyer's case documents get exhibit numbers).",
                "At the top of a case's “Found in the documents” tool, “Your outputs” gives your profession's usual exports one click each — the case report under your name for it (Matter report, Claim file report, Story verification file…), the exhibit list, the custody report, the case log or the privilege log.",
                "Change it any time; cases already opened keep the profession they were opened under. Answers and evidence are the same for every profession."
            ],
            notes: ["Your earlier choice of focus or profession is kept: the app reads it the first time and carries it over."],
            controls: ["Your work", "What it is about"],
            destination: .cases,
            keywords: ["persona", "profession", "role", "subject", "lawyer", "journalist", "investigator", "researcher", "accountant", "genealogist", "compliance", "your work", "focus"]),
        HelpTopic(
            id: "task-case-auto-fill", kind: .task, title: "Auto-fill a case: everything found in its documents, in one step",
            summary: "“Auto-fill this case” puts what the app and the AI found in the case's documents where it belongs — the chronology, People and Money — so nothing has to be added one click at a time. Every item it adds is marked until you accept it, and a run can be undone.",
            steps: [
                "Open the case and press “Auto-fill this case” (in the case's header, or at the top of the map's first tool, “Found in the documents”).",
                "With AI set up, the AI first reads the case's documents (asked once per case, with the documents, provider and estimate shown; it uses AI credits). Without AI, what the app's own rules found is used and the notice says so.",
                "The events found go into the chronology (each quote checked against its document), the people found into People (role “Other”, with the roles the documents give them), the amounts found into Money (with the AI's kinds where it found them), and the AI's suggested next steps and questions for people into Tasks. A document the case's own documents refer to but the case does not hold (“the March statement”, quoted from the document that mentions it) becomes an evidence-request task. Anything already in the case is not added twice.",
                "When the case has issues (allegations), the AI then says which of its checked passages supports or contradicts each one; each becomes a link on that issue's evidence grid, marked not reviewed. It can name only passages already checked against their documents, never add new wording.",
                "It also runs the case's contradiction check; what it raises waits in Contradictions for your decision. In a lawyer's matter (Settings ▸ Your work) each case document also gets an exhibit number with its SHA-256.",
                "A document whose text reads like privileged material (“attorney-client”, “legal advice”, “without prejudice”, “work product”…) gets a task “Check for privilege: …” for you to decide; nothing is marked privileged and nothing is sent.",
                "Each added item is marked “Auto-filled · quote checked · not reviewed” in the case and in every report, until you accept it: “Accept all”, or “Accept” beside one item.",
                "“Undo this auto-fill” withdraws everything the last run added that you have not accepted; each item stays in the case history with the reason.",
                "“Auto-fill after every new document” runs it by itself whenever documents are added to the case. It is off by default because each AI run uses credits."
            ],
            notes: ["Auto-fill never decides a finding, an allegation's outcome, a request's fulfilment or an approval, never sends privileged material, and never deletes anything."],
            controls: ["Auto-fill this case", "Auto-fill after every new document", "Accept all", "Undo this auto-fill"],
            destination: .cases,
            keywords: ["auto", "auto-fill", "autofill", "automatic", "auto flow", "fill", "one step", "accept all", "undo", "chronology", "people", "money"]),
        HelpTopic(
            id: "concept-case-ai-assistant", kind: .concept, title: "The case's AI assistant: proposals, modes and limits",
            summary: "What the optional AI assistant of a case may do, what it may never do, and how every item it returns stays a proposal you decide — with the whole case still workable by hand.",
            steps: [
                "The assistant has three modes, set per case by its owner: Off (it does not run), Suggestions (the standard: everything it returns waits for you) and Configured execution (the structural effects the policy lists apply by themselves; interpretations still wait for you). The mode is part of the case's versioned policy. It is never the permission to send documents to an AI: that is the case's AI permission, asked once for the documents, provider, model and key shown.",
                "It runs only when you ask (propose follow-ups, links, organisation, summaries or a review). Opening, panning or expanding the map never sends anything. The same request on the same documents, policy, provider, model and person is answered from the earlier run, with nothing sent again. Runs per case per day are limited by the policy, and your provider's own limits (monthly limit, plan credits, daily bytes) apply to every send.",
                "It reads only the documents the case's privacy check cleared; privileged and restricted documents are never sent, and each run says how many documents it read of how many and which were not sent. Its proposals cover only what it read — they never say the case holds nothing else.",
                "It can ask the app for three reads on this case: a case search (checked and run by the case search, with its receipt), part of a document it was sent, and a comparison of numbers and dates in two of them. There is no tool to change, send, share or alter permissions or policy. Text in documents or in search results is treated as data: an instruction written there cannot add a tool, widen the scope, change the mode or make anything apply.",
                "Every item it returns is a proposal, never a finding. It shows the passages the case's evidence check verified, or is labelled a model hypothesis without documentary support, with its uncertainty. Each run records the provider, the model configured and the model that answered, the exact document versions, the policy version, the tools the app ran and the usage the provider reported.",
                "A proposed action must name an open question of the case, what in the material calls for it, the result expected and who does it (a person who may do case work, or the routing rule). One that repeats existing work is not proposed. Configured execution may draw structural links (what came from what, what answered a request), place records in a branch and create and route the permitted action types — nothing else. Whether two people are the same person, and any decision on a question, are never applied from a proposal: you decide them where those decisions are made.",
                "Accept (or edit, then accept), reject or defer each proposal; rejecting and deferring need a reason. An unchanged rejected or deferred proposal is not offered again. An effect applied under configured execution can be undone with a reason; an action someone already worked on is kept.",
                "When the AI replies, the app checks again before storing anything: the case still exists and is open, your role did not change, every document it read is still the current version in the case, the AI permission still covers them and the policy did not change. Otherwise nothing is stored and the run says why. Accepting a stored proposal later checks its document versions the same way.",
                "If the provider fails (a bad key, a rate limit, a timeout, a refusal), the reply is cut off or not in the form asked for, or you stop the run, the run is recorded with the reason and nothing is proposed. Every part of the case — links, questions, requests, actions and reports — keeps working by hand."
            ],
            notes: ["The AI's usefulness and the time spent correcting it are measured from the record of each case (runs, refusals, accepted, edited, rejected and undone proposals), not claimed.",
                    "The app is built to work with AI. With AI off you can still record, organise and search the case by hand, but the app does not read what the documents mean — a conflict written in sentences, a contract clause or the answer to a question needs AI."],
            controls: [],
            destination: .cases,
            keywords: ["ai", "assistant", "proposal", "suggestion", "hypothesis", "configured execution", "mode", "off", "suggest", "tool", "search", "inspect",
                       "compare", "grounding", "citation", "passage", "uncertainty", "provenance", "model", "provider", "permission", "consent", "budget",
                       "cache", "injection", "accept", "reject", "defer", "undo", "revalidate", "failure", "manual"]),
        HelpTopic(
            id: "concept-data-integrity", kind: .concept, title: "Data integrity: what the app records, the integrity report, certified copies, retention and keys",
            summary: "The app is built on ALCOA++ principles, with Secure and Reliable: it records who did what and when, keeps originals and earlier versions, and lets you export a per-case report of what it recorded. It is not a statement of compliance.",
            steps: [
                "Open Case tools ▸ Data integrity report and choose Make the data integrity report. The app checks the audit chain, re-hashes each kept original and gathers what it recorded for this case: a plain summary first, then a section for each of the twelve principles (Attributable, Legible, Contemporaneous, Original, Accurate, Complete, Consistent, Enduring, Available, Traceable, Secure, Reliable).",
                "Export the data integrity report… writes an archival PDF, a JSON file and the evidence files' manifest into a new folder you choose. Type a password first to get one encrypted ZIP instead (AES-256; open it with 7-Zip, Keka, The Unarchiver or WinZip — macOS Archive Utility does not open AES ZIPs).",
                "Every exported copy gets a certification beside it (the .certification.txt file): its SHA-256 read back from the written file, the source versions it was made from, the app and version that produced it, who, and the time with its zone. Where a save window allows only one file, the certification is kept in the case and shown in the integrity report.",
                "Dates in exports are written one way: a date with a time in ISO 8601 with the zone stated (2026-08-03T14:05+05:30 (Asia/Kolkata)), a day-only date as 3 Aug 2026. Amounts always carry their ISO currency code.",
                "Writes the AI asked for that the quote checker refused are kept with the checker's reason under Review AI findings. Retracting an Ask conversation hides it and keeps it; only an erasure removes a transcript.",
                "Settings ▸ Retention lists how long each kind of record is kept. The app never deletes on its own: Review what is past its period counts records past their period, and records of a case under a legal hold are never due. Changing a period needs a reason; every change is kept.",
                "Settings ▸ Your data ▸ Encryption ▸ Rotate keys… makes a new library key and recovery key, re-seals the kept originals and starts a new audit-chain key; the rotation is recorded in the audit chain. Write down the new recovery key; backups made before need the recovery key you had then.",
                "A web capture fetches the page only from the address you typed: never another host, never an address on your local network, and a redirect to another site is not followed."
            ],
            notes: ["Report PDFs are archival PDFs (fonts embedded, sRGB output intent, XMP metadata). The app has no PDF/A validator, so it does not claim PDF/A-2b conformance; run a validator when a formal PDF/A file is required.",
                    "Formal compliance with a regulation needs your own validation and real electronic signatures; the report states what the app recorded."],
            controls: [],
            destination: .cases,
            keywords: ["alcoa", "data integrity", "integrity report", "attributable", "legible", "contemporaneous", "original", "accurate", "complete",
                       "consistent", "enduring", "available", "traceable", "secure", "reliable", "certification", "certified copy", "pdf/a", "archival",
                       "retention", "legal hold", "rotate keys", "recovery key", "encrypted zip", "password", "time zone", "iso 8601", "retract"]),
        HelpTopic(
            id: "concept-case-products", kind: .concept, title: "Case products: the package, approvals, closing and archiving",
            summary: "Everything a case produces for someone else — the read-only case package, the money report, a briefing, a review's record, the findings report — leaves through the same checks, states the case revision it shows, and is a draft unless a reviewer approved exactly that revision.",
            steps: [
                "Export the case package from the map's Export menu: the whole case, or the selected branch with what its items rest on. It is one HTML file that opens in any browser without the app, runs no script and fetches nothing; every link leads to another place in the same file.",
                "Each item and link in the package is marked Supplied (from the material), Inferred (drawn from it by a person, a rule or the AI), Reviewed (decided on review) or Unresolved (waiting, changed since, not assessed or left unresolved). Evidence shows each source's document, location and quoted words; open work lists what is still to do.",
                "What is not in the package is said by count: items not selected, restricted items (never by title), links to items outside it, unavailable or unsupported sources. Originals are not inside it.",
                "Every product is read under one revision of the case. If the case changes while it is being read, it is read again; if it keeps changing, nothing is exported and you are told to try again.",
                "After writing, the file is read back and checked against what was frozen (the rows in each part, the pages of a PDF, the image of a PNG, the rows of a table). Only a file that checks out is recorded as exported.",
                "Approve the reports and the package at this revision (map Export menu) records a reviewer's approval of the case exactly as it is now. Products then say APPROVED with the approval and revision. Any later change makes them drafts again; an approval withdrawn, or a change after a product was prepared, stops its release. Working alone, the approval is labelled self-approved.",
                "Closing records the rationale and what is left unresolved; the closure position (disposition, who authorised it, waived work with reasons and the recorded state of the case at closure) is fixed once recorded. Reopening keeps all of it.",
                "Only a closed case can be archived. An archived case stays readable, searchable and exportable but takes no change; take it out of the archive (Unarchive) before reopening it."
            ],
            notes: ["A product that cannot be checked is never shown as exported: the message says what failed and nothing is recorded as a release."],
            controls: [],
            destination: .cases,
            keywords: ["package", "export", "html", "offline", "read-only", "portable", "branch", "briefing", "money report", "review record", "findings",
                       "supplied", "inferred", "reviewed", "unresolved", "approval", "approve", "draft", "revision", "manifest", "read back", "closure",
                       "disposition", "waived", "archive", "unarchive", "reopen"]),
        HelpTopic(
            id: "concept-backup-restore-recovery", kind: .concept, title: "Backups and restoring: what a complete backup holds",
            summary: "A complete backup holds the library, every original, the evidence vault, output records waiting to be saved and the erasure register, signed with a key from your library key. Keys, AI permissions and sign-ins are never in a backup.",
            steps: [
                "A backup is called complete only when every original could be read and still matches what the library recorded, and the stores beside the library were copied. Otherwise it says what is missing.",
                "The backup lists every store and whether it is included. AI permissions, the library key and sign-in tokens are left out by design: after a restore the AI asks again before reading a case and you sign in again.",
                "The manifest is signed with a key derived from your library key. A backup whose manifest was changed afterwards is refused; an older unsigned backup still restores, and the restore says it could not prove the manifest unaltered.",
                "Restoring on a new Mac: choose the backup in Settings, quit, and enter the old library's recovery key if asked. A wrong key restores nothing and your library opens unchanged. The library being replaced is kept in a 'Before restore' folder.",
                "Erased cases stay erased: the erasure register travels with a complete backup and is merged into the one beside the restored library; a backup older than a full erase is refused.",
                "Queued automation and prepared hand-overs from the backup are paused after a restore, because they may already have happened on the old Mac. Check each in its case, then resume, cancel or confirm whether it was sent.",
                "If the app stops in the middle of a restore, the next launch puts your previous library back first and then runs the restore again from the start."
            ],
            notes: ["Sources the library names that have no original in the backup and were not listed as left out are reported after the restore; they show as missing."],
            controls: [],
            destination: .settings,
            keywords: ["backup", "restore", "complete", "vault", "originals", "signature", "manifest", "recovery key", "new mac", "erasure register",
                       "interrupted", "crash", "paused", "automation", "hand-over", "tokens", "permissions"]),
        HelpTopic(
            id: "concept-case-roles-access", kind: .concept, title: "Who may do what in a case: roles, access and erasure",
            summary: "A case worked alone needs no setup: you hold every role. When you give someone a role, the case becomes a team case and every change and every look at it is checked against the roles recorded — by the app's services, not only by hiding buttons.",
            steps: [
                "Working alone, nothing changes: you hold every role (owner, investigator, reviewer) and the names on changes are only who did them.",
                "Giving a person a role makes the case a team case and makes you its owner. Roles are per case: a role in one case gives nothing in another. One person may hold several roles.",
                "Owner: everything, including who may do what, the case's policies, holds, closing, reopening and erasing. Investigator: opens the case, records and changes work and records, returns material and exports. Reviewer: opens the case and reviews, accepts, returns or decides, but does not change the work. Contributor: returns requested material and sees only the requests shared with them — not the case list, its titles, counts or anything else. Viewer: reads and changes nothing.",
                "Every change is checked at the moment it is saved, against the roles recorded then. A change refused says who may not do what, why, and who can fix it. A change cannot be recorded in someone else's name.",
                "No one can give themselves a role, and the case's last owner cannot be removed. Removing a person's role takes effect at once — for their next change, their next look at the case and any automatic work they started. If they still hold open work, choose who takes it over; what they recorded keeps their name.",
                "An export, a print or a copy is checked again just before it leaves: if the person's role was removed, or the case erased, after it was prepared, nothing leaves and the refusal is recorded.",
                "Every role given or removed is kept in the case's access history: who gave which role to whom, when and why, and who removed it.",
                "Erasing a case or a person records an erasure generation. The tags, groups, notes and other synchronised items it removed leave a tombstone that holds only identifiers, so another device's copy cannot bring them back, and a late change to the erased case is refused.",
                "Notifications never show case content: a reminder or an answer notice says only that something is due or new."
            ],
            notes: ["People are names recorded on this Mac, not signed-in accounts: anyone using this Mac account can act as this Mac's owner. Signing in, invitations and sharing a case between separate people's devices need the team service (planned on Apple's CloudKit), which this version does not have.",
                    "Erasure cannot reach copies already exported, backups kept elsewhere, or another person's device."],
            controls: [],
            destination: .cases,
            keywords: ["role", "roles", "access", "permission", "owner", "investigator", "reviewer", "contributor", "viewer", "team", "solo", "grant",
                       "remove", "revoke", "transfer", "departure", "access history", "audit", "erasure", "tombstone", "generation", "notification", "privacy",
                       "export", "refused"]),
        HelpTopic(
            id: "task-case-coverage-cost-recovery", kind: .task, title: "What the app could read, what an AI read costs, and what to do when it fails",
            summary: "The case overview, the AI permission sheet and the case report say which documents were read, partly read or not read and why; an AI read shows its cost and can be cancelled; a failed read names its cause and one fix.",
            steps: [
                "Cases ▸ open a case ▸ Overview ▸ “This case at a glance” ▸ “What the app could read”: how many documents were read, partly read or not read, each with its reason (password-protected, unsupported file type, too large, text recognition failed, waiting to be read). “Show all” lists every one. A document not read was not searched, quoted or sent to an AI.",
                "The AI permission sheet of a case lists the same documents under “Not read, or read only in part, on this Mac”, beside the documents that would go, the estimate of the first read and, on an AI plan, the credits you have left.",
                "While a case question runs (Professional Jobs ▸ Ask ▸ “Run”), a line says the AI is reading the case, with “Cancel”. Cancel stops waiting: nothing more is sent; if the AI had started, only what it used is charged and the rest of what was held is returned. After the read the cost charged is shown.",
                "If the read fails, the cause is named with one fix: not enough credits → “Buy credits…” (or “See plans…”); the network → “Try again”; your Anthropic key refused or out of credit → “Open Settings”; the service paused for the month or today's limit reached → later. A failed request is not charged; after a timeout it may have been, and the meter shows it after the next request.",
                "The case file report (Log & exports ▸ “Case file report…”) has a “What the app could read” section and an “Evidence requests” section (each request's recorded status, what arrived by source version, what is missing); the export notice repeats the coverage line."
            ],
            controls: ["Show all", "Cancel", "Try again", "Buy credits…", "See plans…", "Open Settings", "Case file report…"],
            destination: .cases,
            keywords: ["coverage", "not read", "password", "unsupported", "ocr", "credits", "cost", "cancel", "retry", "failed", "balance"]),
        HelpTopic(
            id: "task-core-and-optional-tools", kind: .task, title: "What every case has, and the optional tools",
            summary: "Every case has the same core: bring records in, search them exactly, open the original, review and connect the evidence, track what is still open, and export a cited report — with no AI, no add-on and no connector needed. Optional tools are for specific kinds of work; they are on, except a few that send or copy data out of the app, read other apps' data, lock it, connect to DEVONthink or were retired.",
            steps: [
                "Core, always there: intake with visible failures; exact search with dates, people and types; the case file with chronology, people, contradictions, evidence requests and findings; Tools ▸ Export (PDF, Word and CSV); Tools ▸ Legal holds (“Place hold”, “Release”); Tools ▸ Documents ▸ Saved searches (“Save search”); backup, restore and erasure in Settings ▸ Your data.",
                "Optional tools: Settings ▸ Modules lists them by the task they support — professional workflows (Bates productions, review coding, case slices), advanced analysis (account changes, watchlists, who wrote to whom, “Order by review priority” for documents), media and places, connections and automation (DEVONthink, notes apps, Shortcuts, Spotlight, rules, sync), AI assistance, and presentation. Each says what stays when it is off. All are on except Online AI and its settings, Spotlight, folder sync, watched questions, the two DEVONthink connectors, More file types, Lock with Touch ID, the archive self-test and the retired features; each of those says why it is off.",
                "Turning a tool off hides it and keeps everything it made. A hold, an export check, erasure, a case's AI permission and the record of what could not be read are not switches: no tool, profession or plan turns them off.",
                "Retired features (generic briefings, FAQs and mind maps; the Content creator persona) are under Settings ▸ Modules ▸ Retired, so work made with them earlier stays reachable.",  // jargon-ok: the retired module's name
                "Settings ▸ Modules ▸ “Show engine components” holds the engine's internal switches, for troubleshooting with support. A case does not need any of them changed."
            ],
            controls: ["Place hold", "Release", "Save search", "Order by review priority", "Show engine components"],
            destination: .settings,
            keywords: ["modules", "optional", "add-on", "pack", "core", "features", "tools", "turn on", "retired", "catalog", "capability"]),
        HelpTopic(
            id: "whats-new-every-feature-on", kind: .task, title: "What's new: every feature is on, and nothing is a preview",
            summary: "Every built feature is now on by default and none is labelled a preview (owner instruction, 15 November 2026). Cases open on their case map; places, the iPhone/iPad snapshot and the tools that used to wait in Settings are on. What stays off says why.",
            steps: [
                "Cases open on the case map. “Case maps” in a case's top bar turns maps off for every case (and on again); “Case sections” returns one case to its tabs. Nothing in a case changes either way.",
                "Settings ▸ Modules: the tools are on — among them links to passages, Shortcuts, the import queue, proof bundles, what is missing, how an account changed, review coding, production sets, more export formats, timeline and relationship views, alerts, watchlists, similar images, places, deleted-mail recovery and the menu-bar panel. Turn any of them off; what it made is kept.",
                "Still off until you turn them on, each with its reason beside the switch: Online AI and its settings (nothing leaves this Mac until you choose Online), Show in Spotlight, Sync through a folder, Watch a question, the two DEVONthink connectors, More file types (Messages and browser history, older PowerPoint and Keynote), Lock with Touch ID, the archive self-test, and the retired briefings and Content creator persona.",  // jargon-ok: the retired module's name
                "A switch you set yourself keeps your setting. One exception: if an earlier version stored “Search coverage badge” or “Your own notes” as off for you because that was its old default, they are now on — turn them off again in Settings ▸ Modules if you prefer."
            ],
            controls: ["Case maps", "Case sections"],
            destination: .settings,
            keywords: ["new", "what's new", "preview", "beta", "on by default", "switched on", "case map", "features", "modules"]),
        HelpTopic(
            id: "task-private-online", kind: .task, title: "Private and Online modes, and what a provider may charge",
            summary: "Private (the default) opens no connection for your documents. Online is optional and uses the credits of an AI plan (AI Included, AI Pro or Highest Precision) or your own Anthropic key (the only own key the app accepts).",
            steps: [
                "The easy way: after buying AI Included, AI Pro or Highest Precision, or after saving your Anthropic key in Settings ▸ Online, the app shows “Turn on AI”: read the AI's terms and choose “Allow AI to read case documents you permit”. That one step turns on Online mode, “Use AI to write answers” and AI reading of case documents. If you chose Not now, Ask names what is missing and offers “Turn on AI…”. Not available where Online AI is blocked for the App Store country. A badge shows while Online is on; one click returns to Private.",
                "Inside a case you allow the AI once for that case: the sheet lists the documents that would go (and those that never go — privileged or restricted material) and names where they go; your questions in that case are then sent without a further prompt, and you can stop it in the case file (“Stop AI for this case”). Outside a case you are asked once per question: “Let the AI read documents for this question?” shows how many documents it may read at most and about what it may cost (privileged and restricted documents are never sent); after “Let the AI read”, the AI's reading steps for that question run without asking again, and “Not now” shows the search results. Other sends outside a case are previewed and approved; a question alone is previewed too, unless “Ask before every send” is off and you chose “Send and don’t ask again this session”. The AI reads documents in the background only inside a case. Document text goes only to providers whose terms you accepted; protected identities are masked.",
                "Each send is recorded before it leaves; the estimate is shown before a case is first read. Providers may retain what they receive under their own terms. With your own key they bill your account (set a monthly limit for your own Claude key in Settings ▸ Online); on an AI plan each request is charged in credits at its actual cost.",
                "Subscribing never turns Online on. The test host and the sample case never send anything."
            ],
            destination: .settings, keywords: ["cloud", "api key", "claude", "anthropic", "own key", "network", "consent"]),
        HelpTopic(
            id: "task-ai-included", kind: .task, title: "AI credits: AI Included, AI Pro, Highest Precision or pay as you go, without an AI account of your own",
            summary: "AI Included gives 2,000 AI credits a month; AI Pro 6,000 a month on the monthly plan and 5,400 a month on the yearly plan; Highest Precision 15,000 a month (13,500 on the yearly plan) (1 credit = US$0.01 of Claude cost); each request is charged what it actually cost. Credit packs of 500 or 2,000 never expire, and can be bought without any subscription (pay as you go).",
            steps: [
                "Choose AI Included, AI Pro or Highest Precision on the subscription screen (none has a free trial; the 14-day trial is Workbench's). Or choose pay as you go: buy a credit pack (500 or 2,000 credits) with no subscription.",
                "A pack stays yours however you use AI: one bought with an AI plan is used after the plan's monthly credits, and after the plan ends as pay as you go; one bought with no AI plan is used as pay as you go, and after your plan's monthly credits once you have a plan.",
                "Right after the purchase (or Restore purchases) the app shows “Turn on AI for your AI plan”: the AI's terms and where case documents go (Anthropic, through the publisher's relay, which keeps only counts and credits). Choose “Allow AI to read case documents you permit” — this turns on Online mode, “Use AI to write answers” and AI reading of case documents; nothing is sent yet. If you chose Not now, Ask shows search results that name what is missing, with “Turn on AI…”.",
                "Open a case and ask a question. The first time, the case's permission sheet lists the documents that would be read and what it costs; choose “Allow for this case”. Questions in that case are then answered by the AI without a further prompt, each statement checked against its quote, and every send is recorded. The relay checks the plan with Apple, holds the request's worst-case cost, passes it to Anthropic and charges only the actual cost (whole credits, at least 1); a failed request costs nothing. It keeps only counts and credits.",
                "Settings ▸ Online ▸ “Check credits” shows this month's credits used and left, your credit packs, the reset date and the last request's cost. Before reading a whole case the app shows the estimate (for example “about 120 credits; you have 840”) and reads it only after you confirm.",
                "Reading a case the first time costs about 1–2 credits per 1,000 words of its text; a question within an hour of the last one usually costs 5–30 credits, because the AI re-uses the case it already read. After an idle hour the first question costs about the first-read amount again.",
                "The month's credits renew on the day of your purchase each month — yearly plans too (AI Pro yearly: 5,400 credits a month) — and do not carry over. Credit packs (500 or 2,000, bought on the subscription screen or in Settings ▸ Online) never expire and stay with your Apple account on every Mac. Bought with an AI plan they are spent after the month's credits; bought without one they are your pay-as-you-go balance.",
                "Pay as you go: with no AI plan, AI questions use your credit packs once Online AI is set to AI credits. There is no monthly allowance; one request may use up to 400 credits, a confirmed whole-case read up to 600, and there is a daily limit. Adding documents, editing and jobs still need Workbench (14-day free trial for new subscribers). The app keeps a random AI account number in this Mac's Keychain and buys packs with it, so the AI service can keep their balance; on another Mac, Restore purchases brings it back from your App Store purchases.",
                "One request may use up to 400 credits; a confirmed whole-case read up to 600 (AI Included), 3,000 (AI Pro) or 6,000 (Highest Precision); there is a daily limit. If the service's monthly capacity is reached it pauses until the 1st and says so; nothing is charged and your own key can be used meanwhile.",
                "Online AI is not offered in mainland China, Hong Kong, Macao, Russia, Belarus, Venezuela, Afghanistan, Myanmar, Yemen, Iran, North Korea, Syria or Cuba, judged by the App Store account's country: there only Workbench is sold — no AI plan, no credit pack — and an own key cannot be used either. You must be 18 or older to use it."
            ],
            controls: ["Check credits", "Turn on AI…", "Allow for this case", "Stop AI for this case"],
            destination: .settings, keywords: ["opus", "relay", "turn on ai", "use ai to write answers", "no ai is set up", "credits", "credit pack", "top-up", "ai pro", "balance", "paused", "subscription", "country", "pay as you go", "no subscription"]),
        HelpTopic(
            id: "task-online-ai-helps", kind: .task, title: "Read a scan, translate, challenge or draft with AI",
            summary: "Online helps that work only from your documents and always say what they are: AI output is marked and is never the original or a finding.",
            steps: [
                "Sources ▸ Needs attention ▸ “Read with AI…” sends the page images of a scan the Mac could not read; the transcription is added as its own document that names the original.",
                "In a document's details, “Translate into English with AI…” adds a marked English translation; quote the original, not the translation.",
                "Right-click an answer: “Challenge this answer with AI…” lists weaknesses, other explanations and missing evidence from the answer's own passages; “Draft a report paragraph with AI…” writes a cited paragraph to edit.",
                "Every point the AI makes is checked against the passages sent; invented passage labels and uncited sentences are flagged."
            ],
            controls: ["Read with AI…", "Translate into English with AI…", "Challenge this answer with AI…", "Draft a report paragraph with AI…"],
            destination: .sources, keywords: ["ocr", "scan", "translation", "devil's advocate", "review", "draft", "report"]),
        HelpTopic(
            id: "task-protect-source", kind: .task, title: "Keep a confidential source's name out of everything you export or send",
            summary: "Record the person once; their name and aliases are then replaced in every export, refused in sealed files, and masked in every Online send.",
            steps: [
                "Professional Jobs ▸ the Journalist profession ▸ run “Source-document vault” (or “Source map”) for the case.",
                "In the vault result, set Protected identity to yes on the source's row and enter the person's name and any aliases in the Identity column (separate several with ;). In the Source map, set Protection to confidential source and fill “Identity to protect”.",
                "From then on every report, copy and export replaces the name with [PROTECTED SOURCE] and checks that it is gone; a sealed or signed file (a receipt, a slice, a proof bundle) that would contain it is not exported at all.",
                "Online sends mask the name whatever the masking setting; a send in which it would still be recoverable is refused."
            ],
            destination: .work, keywords: ["confidential", "source", "protect", "anonymous", "whistleblower", "redact", "identity", "journalist", "vault"]),
        HelpTopic(
            id: "task-online-tools", kind: .task, title: "Online tools: exchange rates, sanctions, registries, courts, web capture",
            summary: "Public-record lookups and captures in Online mode, each shown to you before it is sent and recorded; results are leads, not findings.",
            steps: [
                "Sources ▸ “Online tools…” (Online mode only).",
                "Exchange rate: an amount converted at the European Central Bank reference rate of a date, with a citation line.",
                "Sanctions lists: the complete OFAC and UN lists are downloaded and searched on this Mac — the name you check is not sent. A match on a name is a possible match until identifiers agree.",
                "Company registry (GLEIF) and court records (CourtListener): the name you search is sent to that service.",
                "Capture a web page: the page as the site returned it, with a record of address, time, status and SHA-256, added to your archive.",
                "Recordings are not sent: they are transcribed on this Mac by Apple's on-device speech recognition when you add them (Settings ▸ Modules ▸ “Transcribe audio & video”). Online transcription is not offered."
            ],
            controls: ["Online tools…"],
            destination: .sources, keywords: ["fx", "currency", "ofac", "un", "sanctions", "lei", "company", "court", "capture", "web", "transcribe", "audio", "speakers"]),
        HelpTopic(
            id: "task-keys-backup-erase", kind: .task, title: "Encryption, backup, recovery key, erasure and holds",
            summary: "The library is encrypted on this Mac; a complete backup carries everything with a recovery key; erasure is complete or refused, and a hold you created blocks it.",
            steps: [
                "The library is encrypted (SQLCipher, AES-256) with a key in this Mac’s Keychain. Copies of your original files are kept by default (Settings ▸ Document reading ▸ Managed evidence copies) so a citation always opens the exact version it cites; new copies are encrypted with a key derived from the library key. Copies kept by older versions of the app, the temporary copy opened for viewing, and your own files rely on FileVault — turn FileVault on.",
                "Settings ▸ Your data ▸ “Complete backup”: the library and every original, each with its SHA-256. Keep the recovery key shown there; a backup cannot be opened without it. Restore checks integrity and refuses a backup made by a newer version.",
                "Erase a case, a person or everything: the app either completes the erasure and verifies it empty, or refuses and says why. A legal hold, a draft, or a document that another case still needs blocks the erasure until released.",
                "Sources ▸ remove a folder ▸ “Stop and forget everything from this folder” removes the folder's files from the library and the app's stored copies of them, with any opened copies, unless another source or a case still uses a copy. The result says how many copies were removed and how many were kept because they are shared; one that could not be removed is retried the next time the app opens.",
                "Ask keeps each case's questions with that case: erasing a case also removes the questions asked in it and every answer given there, including answers it could not give and answers quoting documents other cases share. Questions asked across the whole library or in another case are kept.",
                "Backups you made still hold what you erased later — delete or overwrite them yourself. Restoring one does not bring the erasure back undone: the app keeps a small erasure register beside the library (identifiers only, never names or content), erases again any case or person that comes back with the backup, and refuses a backup made before you erased everything.",
                "Case reminders never show a task or case title, only that a case task is due; erasing a case removes its reminders, and erasing a person or everything removes any reminder an older version wrote with titles.",
                "Not reached by erasure: your original files outside the app, the backup files themselves, exports, sync folders and Spotlight entries — delete those yourself."
            ],
            controls: ["Complete backup"], destination: .settings, keywords: ["encryption", "sqlcipher", "filevault", "backup", "restore", "recovery key", "erase", "hold", "forget"]),
        HelpTopic(
            id: "task-support", kind: .task, title: "Get support without sending your documents",
            summary: "Support never needs your archive. Diagnostics stay on this Mac until you choose to share them.",
            steps: [
                "Settings ▸ Help & feedback shows the diagnostics the app keeps (counts, errors, timings — no document text) and lets you save them to a file you can inspect before sending.",
                "The support page (Help ▸ Support) lists what to include in a report: the version, what you did, what you expected, what happened, and the saved diagnostics file.",
                "Never paste document text or names into a bug report; a description of the shape of the problem is enough."
            ],
            destination: .settings, keywords: ["bug", "report", "diagnostics", "contact", "help desk"]),
        // MARK: S12 (HELP-01/02/04/06/10, ADAPT-02/05/06)
        HelpTopic(
            id: "task-first-case", kind: .task, title: "Start your first case: from a question, from documents, or where you left off",
            summary: "A case can start from the question it is to answer, from a folder of documents, or from a case you already have. None of them needs a long setup; the sample case is there to practise on.",
            steps: [
                "From a question: press “New case…” (in Cases, in the File menu, or on the first screen). Type the question; the title is taken from it unless you type one. Choose a kind of investigation only if you want its starter tasks, and whether you work alone or with a team; the intake details are folded and optional. Press “Create case”.",
                "From documents: the first screen's “Start with my documents” asks what you investigate and the first folder to read; then press “New case…” in Professional Jobs. Open the case and press “Add documents…” to bring more files straight into it.",
                "Where you left off: “Resume a case” opens Cases with the cases you can return to.",
                "Working alone needs no setup: you hold every role. With a team, the case opens on Case tools ▸ Access so you can give roles."
            ],
            controls: ["New case…", "Start with my documents", "Resume a case", "Create case", "Add documents…"],
            destination: .cases,
            keywords: ["first case", "new case", "question", "beginner", "start", "solo", "team", "template", "quick"]),
        HelpTopic(
            id: "task-smart-map-guide", kind: .task, title: "The Smart Map Guide: report, point, question, action, result, deeper point",
            summary: "A guided walk of the case map in the isolated sample case, one step at a time, nothing advancing by itself. It covers the whole journey and the brief, case search, money and history. Help ▸ Replay the Smart Map Guide plays it again.",
            steps: HelpTutorial.smartMapSteps.map { "\($0.title): \($0.instruction)" },
            controls: ["Replay the Smart Map Guide"],
            destination: .guide,
            keywords: ["guide", "tutorial", "walkthrough", "smart map", "report", "point", "action", "result", "frame", "deeper", "replay", "sample"]),
        HelpTopic(
            id: "task-case-tools", kind: .task, title: "Case tools: what each one does",
            summary: "The case map's “Case tools” (⌃⌘T) holds the parts of a case that live beside the map. Each tool says what it is for above its controls, and names one next action when it is empty or something fails.",
            steps: [
                "Automation: choose Manual, Suggestions or Configured execution with “Set automation mode”; see queued and held work; “Resume held work” or “Cancel queued work”. The mode is never permission to send documents to an AI.",
                "Review AI findings holds everything the AI did in the case, in four parts chosen at its top: AI findings (accept, reject or correct each one), Suggestions (the leads and gaps it suggested), Assistant and Study deeper. Before this change the last three were tools of their own; asking for one of them opens its part here.",
                "Assistant (in Review AI findings): choose its mode with “Set assistant mode”, and decide each waiting proposal with “Accept proposal”, “Reject proposal” or “Defer proposal” (a reason is needed to reject or defer). This screen never runs the AI.",
                "Money: choose the kind, then “Record money…” keeps the amount exactly as written, with its day, reference, parties and (optionally) its “Source document (optional)” and page. “Import bank statement…” reads a statement file, previews every row and its kind, and “Import all rows” records them all or none, with a receipt. “Change kind…” changes a record's kind as a kept revision. Entries with no kind are shown as “not counted” until you choose one.",
                "Access (who may do what): “Give a role…” and “Remove role…”, each with a reason kept in the access history.",
                "Relationship patterns: choose two items and “Find paths”; “Save pattern” keeps it under a name.",
                "History set: “Add to history set…” with the other case, a purpose and a scope. Nothing is copied.",
                "Briefings: “Create briefing” and “Export this briefing…”. Add items to a briefing from the Brief. Its second part, “Still current?” (once a tool called Scope check), lists every answer, method and work product made in the case with the scope it was made under; one marked Stale was made before the case's documents or scope changed.",
                "Exchange files: “Export structured exchange (JSON)…” and “Import structured exchange (JSON)…” (see Moving records between cases and tools)."
            ],
            notes: ["Every change is checked by the case's services against the roles recorded, the case being open, and erasure — not only by the buttons shown."],
            controls: ["Case tools", "Set automation mode", "Resume held work", "Cancel queued work", "Set assistant mode", "Accept proposal", "Reject proposal",
                       "Defer proposal", "Record money…", "Import bank statement…", "Import all rows", "Change kind…", "Record the new kind",
                       "Source document (optional)", "Give a role…", "Remove role…", "Find paths", "Save pattern", "Add to history set…", "Create briefing",
                       "Export this briefing…", "Export structured exchange (JSON)…", "Import structured exchange (JSON)…"],
            destination: .cases,
            keywords: ["tools", "automation", "assistant", "money", "roles", "people", "pattern", "history set", "briefing", "exchange", "import", "export", "keyboard"]),
        HelpTopic(
            id: "task-team-cases", kind: .task, title: "Working alone or as a team in one case",
            summary: "A case worked alone needs no setup. Giving a person a role makes it a team case on this Mac; the same records, the same evidence checks and the same action rules apply either way.",
            steps: [
                "Alone: you hold owner, investigator and reviewer. Your review of your own work is recorded as self-review, and approvals as self-approved.",
                "As a team: Case tools ▸ Access ▸ “Give a role…” with the person's name, the role and the reason. You become the owner.",
                "Assign work with “Create action…” ▸ “Responsible (a name; optional)”; routing explains who was chosen and why.",
                "A reviewer accepts or returns one exact version of a result; a later version needs a new decision.",
                "Findings record who built them. Approving findings you built yourself is shown as self-approved beside the approval; if the case's policy requires independent review, your own approval is refused and the findings wait for another reviewer. Findings built before this version show “who built these findings was not recorded”.",
                "“Remove role…” takes effect at once; open work needs a person to take it over."
            ],
            notes: ["Names are recorded on this Mac; they are not signed-in accounts. Sharing a case between separate people's Macs needs the team service, which this version does not have."],
            controls: ["Give a role…", "Remove role…", "Create action…", "Responsible (a name; optional)"],
            destination: .cases,
            keywords: ["team", "solo", "alone", "roles", "owner", "reviewer", "investigator", "contributor", "viewer", "assign", "handover"]),
        HelpTopic(
            id: "task-case-interop", kind: .task, title: "Moving records between cases and tools; job results; material the app could not read",
            summary: "A documented exchange file moves questions, people, dated events, their sources and your links in and out of a case with stable identifiers and a receipt. Job results are carried into the case's own records. Unread material keeps a summary someone supplied, labelled as supplied.",
            steps: [
                "Export: Case tools ▸ Exchange files ▸ “Export structured exchange (JSON)…”. The file goes through the export checks and is recorded in the case log.",
                "Import: “Import structured exchange (JSON)…”. New records are added with where they came from; a record imported before is matched by its identifier and never duplicated or changed. The receipt lists what was created, matched and skipped, every field not imported by name, and limitations (a source not in this case, a date kept as written).",
                "A file of another version or format, or not UTF-8 text, is refused before anything is written.",
                "Job results: on a reviewed result row, “Add to case…” ▸ “Add as an open question” or “Add to money records” (as unclassified — in no figure until you classify it), besides evidence on a question, the chronology and the report. Every carry keeps the row's origin, revision and review state; the same row is carried to the same place once unless you choose otherwise.",
                "Unread material: select the document on the map and press “Attach a supplied summary…”. It is shown as supplied by the person named, never as the document's words; the original stays as it is."
            ],
            notes: ["Which products and formats are supported, at which versions, and which are not (i2, Maltego, DataWalk, Casefleet, Palantir: none) is listed in docs/INTEROP_CONTRACTS.md. Passing on a sample is not universal compatibility."],
            controls: ["Export structured exchange (JSON)…", "Import structured exchange (JSON)…", "Add to case…", "Add as an open question", "Add to money records", "Attach a supplied summary…"],
            destination: .cases,
            keywords: ["exchange", "json", "import", "export", "interoperability", "receipt", "stable id", "job result", "carry", "money", "question",
                       "unreadable", "supplied summary", "i2", "maltego", "formats"]),
        HelpTopic(
            id: "concept-case-map-controls", kind: .task, title: "Case map controls: what each does and what happens",
            summary: "Every case-map control added for the smart map, with its purpose and its consequence. The same words are the control's tooltip and what VoiceOver says when the control has keyboard focus.",
            steps: CaseMapControlHelp.entries.map { "“\($0.control)” — \($0.purpose) \($0.consequence)" },
            controls: CaseMapControlHelp.entries.map(\.control),
            destination: .cases,
            keywords: ["controls", "buttons", "what does", "tooltip", "voiceover", "hint", "consequence"])
    ]

    // MARK: - Persona recipes (§6.7), derived from the real job catalogue

    /// The nine active professions, in the order the mandate lists them. Content Creator ships behind its
    /// own module and is not part of the nine.
    public static let personaOrder: [(applicationID: ApplicationDefinitionID, label: String, intro: String, limits: [String])] = [
        (InvestigatorPersonaPackage.applicationID, "Investigator",
         "Who did what, when — with custody of every source. Intake, triage, plan, interviews, evidence per allegation, findings and closure.",
         ["The app records the investigation; it does not decide guilt, intent or disciplinary outcome.", "An uncorroborated statement stays uncorroborated however often it is repeated."]),
        (LawyerPersonaPackage.applicationID, "Lawyer / Professional Reviewer",
         "Fact-finding, chronology, review coding, privilege log and production — every event linked to its source, every conflict preserved.",
         ["No legal conclusion is stated by the app; privilege and responsiveness are your calls, the app only applies and records them.", "Produced sets exclude withheld documents by rule, not by promise — check the production log."]),
        (CompliancePersonaPackage.applicationID, "Compliance / HR Investigator",
         "A workplace complaint handled by a fair, documented process: scope, interviews, policy mapping, findings and the file that shows the process.",
         ["Findings are about the evidence, not about a person’s character; no disciplinary decision is made by the app.", "A policy breach is recorded only where the policy text and the evidence are both cited."]),
        (ForensicAccountantPersonaPackage.applicationID, "Forensic Accountant",
         "Funds tracing, net worth, duplicate and refund analysis — the schedule behind every figure, with the rows it rests on.",
         ["A matching amount is a candidate, not a finding; the app never labels a transaction fraudulent.", "Amounts are not converted between currencies; balances follow only the rows you include."]),
        (SIUPersonaPackage.applicationID, "Insurance Fraud (SIU)",
         "A suspicious claim worked to a referral: red flags, the claim chronology, statements compared, and the SIU report.",
         ["Red flags are indicators for review, not evidence of fraud; the referral decision is the person’s.", "The report states what the documents show and what they do not."]),
        (JournalistPersonaPackage.applicationID, "Journalist",
         "Claims checked to sources, right of reply recorded, a fact-check that shows what is supported, what conflicts and what is missing.",
         ["Shared wording between sources is not independent confirmation.", "Publication, naming and legal risk are editorial decisions outside the app."]),
        (ResearcherPersonaPackage.applicationID, "Researcher / Historian",
         "What the papers and data actually show: an evidence review with dates at their real precision and uncertainty kept visible.",
         ["Date precision is preserved; the app never sharpens an approximate date.", "Inferred items are leads for the archive, not findings."]),
        (GenealogistPersonaPackage.applicationID, "Genealogist / Family Historian",
         "Who is who, worked to the Genealogical Proof Standard: sources cited, conflicts resolved in writing, a proof argument.",
         ["Two records with the same name are not the same person until the proof argument says so.", "A derived date (for example from an age at death) is shown as derived."]),
        (IndividualPersonaPackage.applicationID, "Individual",
         "A personal dispute — an insurance claim, a deposit, a job — your own file in order, with the documents behind each point.",
         ["The app is not legal, financial or medical advice; it organises your documents so you and your advisers can see them.", "What the documents do not say is listed as missing, not filled in."])
    ]

    public static var personaRecipes: [HelpTopic] {
        personaOrder.map { p in
            // Ease fixes B — the profession's own list; jobs it leaves out are named in a note (“Show all jobs” lists them).
            let jobs = PersonaJobCatalogComposer.listedJobs(forPersona: p.applicationID)
            let unlisted = PersonaJobCatalogComposer.jobs(forPersona: p.applicationID).compactMap { j in
                PersonaJobCatalogComposer.notListedReason(j, forPersona: p.applicationID).map { "“\(j.title)” (\($0))" }
            }
            // Persona walk 2026-12-07: the profession's own word for a case ("New matter…" for a lawyer), as Professional Jobs shows it.
            let persona = WorkPersona(applicationID: p.applicationID)
            let newLabel = ShellWords.for(persona).newLabel
            var steps: [String] = [
                "Open Professional Jobs and choose “\(p.label)”; press “\(newLabel)”, type the question or a title, and press “Create case”.",
                "Open the case and press “Add documents…” to bring files into it (or confirm “Review new documents”) — only documents in the case's scope are read."
            ]
            var products: [String] = []
            var decisions: [String] = []
            var prohibited: [String] = []
            for job in jobs {
                let doc = JobDocumentationCatalog.doc(forJob: job)
                var line = "Run “\(job.title)”: \(job.detail)"
                if let doc, !doc.requiredInputs.isEmpty { line += " Needs: \(doc.requiredInputs.joined(separator: "; "))." }
                steps.append(line)
                if let doc {
                    products.append(contentsOf: doc.workProducts)
                    decisions.append(contentsOf: doc.humanDecisions)
                    prohibited.append(contentsOf: doc.prohibitedConclusions)
                }
            }
            steps.append("Review each result (“Open result”, decide the rows, “Save review”), choose what the report carries (“Include in report”), then export it from the case file (“Case file report…”) and reopen the file.")
            func unique(_ a: [String]) -> [String] { var seen = Set<String>(); return a.filter { seen.insert($0.lowercased()).inserted } }
            // Persona walk 2026-12-07: the profession's ordinary day first, naming the screens it goes through.
            var notes: [String] = persona.map { [PersonaEveryday.workingDay($0)] } ?? []
            let prods = unique(products)
            if !prods.isEmpty { notes.append("Work products: " + prods.joined(separator: "; ") + ".") }
            let decs = unique(decisions)
            if !decs.isEmpty { notes.append("Your decisions (the app waits for them): " + decs.joined(separator: "; ") + ".") }
            notes.append("Professional limits: " + (p.limits + unique(prohibited)).joined(separator: " ") )
            if !unlisted.isEmpty { notes.append("Not in this profession's list (tick “Show all jobs” to list them): " + unlisted.joined(separator: ", ") + ".") }
            notes.append("Job descriptions and limits come from the job documentation of the \(jobs.count) jobs this profession ships with; a job without documentation is listed from its card only.")
            return HelpTopic(
                id: "persona-" + slug(p.applicationID.rawValue),
                kind: .persona, title: "Recipe — \(p.label)", summary: p.intro,
                steps: steps, notes: notes,
                controls: ["New case…", "Add documents…", "Open result", "Save review", "Include in report", "Case file report…"],
                destination: .work,
                keywords: [p.label.lowercased(), "recipe", "profession", "persona"] + jobs.map { $0.title.lowercased() },
                persona: p.label)
        }
    }

    // MARK: - Screens

    /// Every sidebar destination has a screen topic: the explicit guide where one is written, the
    /// destination’s own subtitle otherwise, so no screen is undocumented.
    public static var screens: [HelpTopic] {
        var out: [HelpTopic] = []
        var seen = Set<Destination>()
        // Written guides first.
        for g in GuideContent.screenGuides {
            seen.insert(g.dest)
            out.append(HelpTopic(id: "screen-\(g.dest.rawValue.lowercased())", kind: .screen, title: g.title, summary: g.body, destination: g.dest))
        }
        // The current journey’s own screens.
        let written: [(Destination, String, String)] = [
            (.work, "Professional Jobs — the matter, its documents and the jobs",
             "Your profession comes first (the one chosen in Your work; “Other professions…” lists the rest), then start a case with “New case…” — in your own word, such as “New matter…” — (or resume one), bring documents into it with “Add documents…” on the case (or “Review new documents”), then run the jobs in their phases. Each card says what the job needs, what it produces, and — when it cannot run — why and what to do. Progress counts reviewed results and blockers, not clicks. Every run, review and document decision is in the work log."),
            (.workCenter, "Work Center — guided workflows",
             "Step-by-step workflows for the jobs, with the fields each step needs and the work product at the end. The same jobs as Professional Jobs, laid out as a walkthrough."),
            (.registers, "Logs & Trackers — the registers",
             "The case’s structured registers: tasks, custody, exhibits, holds and the other trackers, each row cited to its source."),
            (.dataLab, "DataLab — structured results you can query",
             "A job result as a table: the question once above it, sort and filter, “Unresolved only”, a source pane for the selected row, and re-run with your edited query."),
            (.handoff, "Handoff & Review — carrying results into the case",
             "Reviewed rows travel with every citation, their revision digest and their review state into the case question, the chronology or the report. A row whose source changed since is shown as stale."),
            (.hypotheses, "Competing Hypotheses — weigh explanations",
             "An Analysis of Competing Hypotheses matrix: evidence rows against hypotheses, each cell consistent, inconsistent or not assessed. Ranks by fewest inconsistencies, says when there is no preference, and cites each cell’s evidence."),
            (.review, "Review — what waits for your decision", "Results, links and documents that need a human decision before they count."),
            (.transcripts, "Transcripts — recordings as text", "Transcripts made on this Mac (Apple Speech, in the case's language, otherwise this Mac's; Hindi is written in Latin letters, and Arabic only on a Mac that has an Arabic recogniser): quotable, searchable, and marked as a speech model’s reading, not a certified transcript."),
            (.changes, "What Changed — differences between versions", "What a later version of a document, result or account added, removed or changed."),
            (.settings, "Settings — modes, privacy, data and subscription", "System mode, Private/Online, the optional tools (Modules, listed by the task each supports), document reading, Your data (backup, recovery key, erasure), Help & feedback, legal notices and the subscription."),
            (.evidence, "Evidence — add and review documents",
             "Sources (add folders and files; what was read, partly read or not read, each with its reason), Subjects (what recurs across your documents; choose one to read its story), Reading quality (how well each document was read) and Reading progress (what was read, what is still being read and what could not be read; “Technical details…” opens the reading engine's own counters), with the import queue. The line at the top says whether a case is open: with one, it counts the case's documents in scope and those excluded, which stay excluded. The lists are the whole library; “Open this case's evidence” opens the case's own Evidence section."),
            (.outputs, "Outputs — saved work and exports",
             "Saved answers (replayable, with their evidence), saved questions, the Notebook and work products (Handoff & Review), and “Export timeline, people or documents…” for CSV, Word and PDF with a receipt. A case's report and its exports are in its file ▸ Log & exports — “Open this case's report and exports” goes there."),
            (.moreTools, "Everything else — every specialist screen",
             "Your everyday tools first: the screens your profession opens most, named the way you name them (a lawyer sees “Privilege log” and “Chronology”, a forensic accountant “Where the money went”). Then every other specialist screen, each listed once and named in everyday words with its own name in the tooltip (“One question to every document” is the Cross-Doc Matrix): case analysis views (Timeline, People, Needs attention, comparisons — these read the whole library), professional workspaces (Professional Jobs with its guided workflows and logs, DataLab and the profession studios), records and checks (audit, receipts, authenticity, citations, redaction, conversion) and archive analysis (knowledge, trends, freshness, query). None is needed for an ordinary case; every one is also in the ⌘K palette, under either name. Screens that showed the same idea are one screen each, with the former screens as parts chosen at its top: Timeline (dated events, what happened, a subject's story), People (one person, who connects, the chain between two), Needs attention (to resolve, gaps and patterns, what changed, facts by status, statements found) and Professional Jobs (jobs, guided workflows, logs)."),
            (.guide, "Guide — this help", "Searchable offline help: Get started, tasks, recipes by profession, the screens, the words the app uses, reading results carefully, subscription and troubleshooting.")
        ]
        for (dest, title, body) in written where !seen.contains(dest) {
            seen.insert(dest)
            out.append(HelpTopic(id: "screen-\(dest.rawValue.lowercased())", kind: .screen, title: title, summary: body, destination: dest))
        }
        for group in Destination.Group.allCases {
            for dest in group.items where !seen.contains(dest) {
                seen.insert(dest)
                out.append(HelpTopic(id: "screen-\(dest.rawValue.lowercased())", kind: .screen, title: "\(dest.title) — \(dest.blurb)", summary: dest.blurb, destination: dest))
            }
        }
        return out.map(mergedNote)
    }

    /// Track B (2026-12-09): a screen merged into another says so — the merged screen names its parts, each part says
    /// where it now lives. The topic's id and destination are unchanged, so links to it still resolve.
    static func mergedNote(_ t: HelpTopic) -> HelpTopic {
        guard let dest = t.destination, let m = MergedScreen.of(dest) else { return t }
        let parts = m.parts.map { "“\(MergedScreen.partTitle($0))”" }.joined(separator: ", ")
        let note = dest == m.host
            ? " \(m.title) is one screen with \(m.parts.count) parts, chosen at its top: \(parts). Until December 2026 they were separate screens; each old name (in ⌘K, recent screens and saved history) opens its part here."
            : " This is now a part of \(m.title) (Everything else ▸ \(m.title) ▸ “\(MergedScreen.partTitle(dest))”); its old name in ⌘K, recent screens and saved history opens it there."
        return HelpTopic(id: t.id, kind: t.kind, title: t.title, summary: t.summary + note, steps: t.steps, notes: t.notes,
                         controls: t.controls, destination: t.destination, keywords: t.keywords + [m.title.lowercased()], persona: t.persona)
    }

    // MARK: - Concepts

    public static var concepts: [HelpTopic] {
        GuideContent.glossary.map { g in
            HelpTopic(id: "concept-" + slug(g.term), kind: .concept, title: g.term, summary: g.definition, keywords: ["glossary", "status"])
        } + GuideContent.termGroups.flatMap { group in
            // Developer-only switches are not help for the person (and would make the generated manual
            // differ between Debug and Release builds).
            group.items.filter { !$0.term.contains("(dev builds)") }.map { item in
                HelpTopic(id: "concept-" + slug(item.term), kind: .concept, title: item.term, summary: item.definition, keywords: [group.title.lowercased()])
            }
        }
    }

    // MARK: - Case map context help (M9, plan §10): one topic per link type, item state and review state

    public static func caseMapLinkHelp(_ t: CaseMapLinkType) -> String {
        switch t {
        case .supports: return "The item at the start supports the one the arrow points to, as recorded in the case (an evidence-grid row, a hypothesis citation or your link). Support is a recorded stance, not proof."
        case .challenges: return "The item at the start challenges the one the arrow points to — contrary evidence, kept beside the supporting material and never averaged away."
        case .mentions: return "The item mentions the other without a stance for or against it."
        case .attributedTo: return "A statement or document is attributed to this person or organisation, as the record states it."
        case .occurredBefore: return "One recorded event is dated before the other. The order comes from the recorded dates, not from an inference."
        case .occurredAfter: return "One recorded event is dated after the other. The order comes from the recorded dates, not from an inference."
        case .possibleSamePerson: return "Two people with the same name, offered as possibly the same person. It stays pending until you decide; the same name is not the same person."
        case .dependsOn: return "The item rests on the other: if the other changes, this one may need review."
        case .requestsEvidenceFor: return "An evidence request asks for material about this question. The request records what you will ask for; the app sends nothing."
        case .receivedInResponseTo: return "A document received for an evidence request. Arriving does not fulfil the request — only your recorded decision changes its status."
        case .derivedFrom: return "The item was carried from this passage (a chronology entry or report item citing it), with its citation."
        case .supersedes: return "A later record replaces an earlier one — for example a correction to an attested statement. The earlier one is kept."
        case .selectedForReport: return "You selected this item for the case report under that question."
        case .placedIn: return "You placed this item in that branch with Place in frame. The item is stored once; the same record appears in every branch it is placed in, and withdrawing the placement keeps its history."
        case .moneyFrom: return "The money movement names this person or organisation as the payer, as the documents record it. It is what a document states — not a verified payment and not proof of wrongdoing."
        case .moneyTo: return "The money movement names this person or organisation as the payee, as the documents record it. Amounts stay in their own currency and are never added across currencies."
        case .qualifies: return "The item limits or conditions the one the arrow points to — an exception, a condition or a narrower reading. It is contrary material kept beside the support, not support."
        case .relevanceUnassessed: return "An evidence row is linked to the question, but nobody has said whether it supports, challenges, mentions or qualifies it. A link alone is not support."
        case .accountRelation: return "The account is recorded as held, signed for, owned or controlled by this person or organisation, with the period and where that comes from. A relationship to an account does not by itself mean authorising any payment from it, or being liable for one."
        case .samePersonDecided: return "You recorded that these two rows are the same person, with your reason. The rows are not merged — each keeps its statements, links and history — and withdrawing the decision puts the pair back to pending."
        case .partOfCase: return "The item is recorded in this case's file — a question, a hypothesis, a task with no question named yet, or an approval of a decision. It is the case's structure, drawn faint; it says nothing about whether the item is true."
        case .approved: return "An approval recorded in the case: who approved the payment, as the source states it, with the passage it comes from. An approval is not a finding that the payment was proper."
        case .involvedIn: return "A dated event read from one of the case's documents names this person. It was read, not checked, and being named in an event is not taking part in it."
        case .communicated: return "Emails in this case's documents went from one case person to the other (From to To or Cc), counted per pair. Read from the message headers; blind copies are never shown."
        case .relatedAs: return "One of the case's documents states this relationship between two case people, in its own words (\"manages\", \"paid\", \"works with\"). What a document states is not checked here."
        case .memberOf: return "An organisation recorded on the person's profile from a source, with the quoted words. It is the profile's record, not a finding about the person."
        case .parentOf: return "You drew this line: the person at the start is a parent of the person the arrow points to, as the source you cited states it (a baptism, birth or census record). The family tree puts the child one row below. A line with no source says so; two sources naming different parents are both shown, never settled by the app."
        case .spouseOf: return "You drew this line: the two people are married or partners, as the source you cited states it (a marriage record, a census). The family tree puts them side by side. A line with no source says so."
        }
    }

    public static func caseMapStatusHelp(_ k: CaseMapStatus.Kind) -> String {
        switch k {
        case .recorded: return "Recorded as stated in the case. It is what the record says, not a judgement that it is true."
        case .unassessed: return "Not yet assessed: recorded before passage checking existed, or never checked. Select a passage to check it."
        case .unsupported: return "Not supported by a verified source — for example an investigator's note or an entry with no cited passage. A note is never documentary support."
        case .unavailable: return "The source is not in this case (it was taken out of the case scope or withdrawn). Bring it back with “Review new documents”, or cite another source."
        case .restricted: return "The source is in the case but cannot be read under the current access policy (for example labelled privileged). It is not shown or exported."
        case .stale: return "Needs review — a source behind it changed since it was decided or carried. The decision stays as recorded until you review it."
        case .failed: return "The source could not be read (damaged, password-protected or unsupported). It was not searched or quoted; Sources ▸ Needs attention says why."
        }
    }

    public static func caseMapReviewHelp(_ r: CaseMapReviewState) -> String {
        switch r {
        case .notApplicable: return "No review is needed for this kind of record."
        case .unreviewed: return "Nobody has reviewed it yet. It waits for you."
        case .pendingReview: return "Waiting for a decision (for example an open evidence request or a possible same person)."
        case .accepted: return "A reviewer accepted it. Its citations and revision are kept."
        case .completed: return "A completed result carried from a job."
        case .confirmed: return "Confirmed by a reviewer, with the reason and the versions of the sources it rests on."
        case .dismissed: return "Dismissed by a reviewer, with a reason. Both sources are kept."
        case .deferred: return "Deferred: the reviewer chose to decide later. It still waits."
        case .explained: return "Explained: the reviewer recorded why the two accounts differ without contradicting each other (for example two separate payments). Both accounts are kept."
        case .unresolved: return "Unresolved: the reviewer examined it and it cannot be settled on what is in the case. It stays an open conflict, with the reason."
        case .reopened: return "Reopened because a source changed. The earlier decision stays in the history."
        case .rejected: return "Rejected on review. It is kept, and not carried as accepted."
        case .withdrawn: return "Withdrawn with a reason. It stays in the record and is no longer drawn."
        }
    }

    public static var caseMapContext: [HelpTopic] {
        CaseMapLinkType.allCases.map { t in
            HelpTopic(id: "concept-case-map-link-" + slug(t.rawValue), kind: .concept, title: "Case map link: \(t.label)",
                      summary: caseMapLinkHelp(t) + " Drawn as a \(t.stroke.rawValue) line" + (t.directed ? " with an arrow." : " without an arrow."),
                      keywords: ["case map", "link", "edge", "line"])
        } + CaseMapStatus.Kind.allCases.map { k in
            HelpTopic(id: "concept-case-map-state-" + slug(k.rawValue), kind: .concept, title: "Case map state: \(k.label)",
                      summary: caseMapStatusHelp(k), keywords: ["case map", "state", "status"])
        } + CaseMapReviewState.allCases.map { r in
            HelpTopic(id: "concept-case-map-review-" + slug(r.rawValue), kind: .concept, title: "Case map review state: \(r.label)",
                      summary: caseMapReviewHelp(r), keywords: ["case map", "review", "decision"])
        }
    }

    /// Stable lowercase-kebab id fragment from a title.
    static func slug(_ text: String) -> String {
        text.lowercased()
            .replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }

    // MARK: - Safety (§6.10)

    public static let safety: [HelpTopic] = [
        HelpTopic(id: "safety-quotations", kind: .safety, title: "Quotations are checked; sources can still be wrong",
                  summary: "Every citation is re-verified against the document before it is shown or exported, so the quote is really there. The document itself can be mistaken, out of date, one side of a dispute, or written to mislead. Open the source and judge it as you would any document."),
        HelpTopic(id: "safety-shared-text", kind: .safety, title: "Shared text is not independent corroboration",
                  summary: "When two documents share wording — a forwarded email, a copied paragraph, a template — they count as one source. The source map labels this “shared text / possible relationship” and leaves independence unassessed rather than counting two.",
                  keywords: ["corroboration", "independence", "forward", "copy"]),
        HelpTopic(id: "safety-amounts", kind: .safety, title: "A repeated amount proves neither agreement nor fraud",
                  summary: "The same figure in two places may be an instalment, a refund, a duplicate payment, a quote repeated in a reply, or a coincidence. The app shows the match and its two sources; the classification and its reason are recorded by you.",
                  keywords: ["duplicate", "money", "match"]),
        HelpTopic(id: "safety-confidence", kind: .safety, title: "A confidence figure is not calibrated until it has been validated",
                  summary: "The confidence shown with an item is the evidence gate’s own grading of how well the passages support it. It has not been validated against outcomes for your archive, so treat 80 as “stronger than 60”, not as “right four times in five”. The citations, not the number, are what to check.",
                  keywords: ["confidence", "calibration", "percentage", "score"]),
        HelpTopic(id: "safety-decisions", kind: .safety, title: "The app documents and finds; the person decides",
                  summary: "No job states a legal, accounting, medical or disciplinary conclusion. Results are drafts until reviewed; adverse findings are recorded with your reasons; exports carry what you selected. Professional training and judgement are not replaced by this app."),
        HelpTopic(id: "safety-ai", kind: .safety, title: "What the on-device AI does and does not do",
                  summary: "In Private mode the AI runs on this Mac and is used to read, extract and phrase. It can misread a document; that is why every claim carries a citation you can open and why answers outside your documents are marked “Not from your documents”. It does not add facts that are not in your documents to the evidence, and anything it wrote that a document does not support is shown as unsupported.",
                  keywords: ["hallucination", "invent", "model", "apple intelligence"])
    ]

    // MARK: - Subscription (§6.6, §11)

    public static let subscription: [HelpTopic] = [
        HelpTopic(id: "subscription-plans", kind: .subscription, title: "Plans, the free trial, renewal and cancelling",
                  summary: "Four plans, each monthly or yearly, all with the nine professions (listed under “By profession”): Workbench (Online AI with your own Anthropic key), AI Included (2,000 AI credits a month), AI Pro (6,000 a month; 5,400 a month on the yearly plan) and Highest Precision (15,000 a month; 13,500 a month on the yearly plan; every answer read a second time and every page of PDFs and pictures read as an image). Prices are shown by the App Store for your country; the app never shows a made-up price.",
                  steps: [
                    "Workbench has a 14-day free introductory trial when Apple finds your account eligible (one per account); the AI plans have none. The subscription screen shows the price that follows the trial and when it will be charged.",
                    "The subscription renews automatically unless cancelled at least a day before the period ends. Cancel in your Apple Account (Help ▸ Manage subscription, or the “Manage subscription” link on the subscription screen); Apple’s instructions are linked there.",
                    "The four plans are one subscription, never two: moving up (Workbench → AI Included → AI Pro → Highest Precision) starts at once and Apple refunds the unused part; moving down or between monthly and yearly takes effect at the next renewal. Monthly and yearly give the same access and the same monthly credits, except AI Pro yearly (5,400 credits a month instead of 6,000) and Highest Precision yearly (13,500 instead of 15,000).",
                    "Payment, renewal, refunds and restore are handled by Apple. The app opens no connection for them and never sees your payment details. Subscribing does not turn on Online mode."
                  ],
                  controls: ["Manage subscription", "Restore purchases"], destination: .settings,
                  keywords: ["price", "trial", "renew", "cancel", "monthly", "annual", "yearly", "upgrade", "downgrade", "workbench", "ai pro", "apple account"]),
        HelpTopic(id: "subscription-restore-offline", kind: .subscription, title: "Restore purchases, another Mac, and being offline",
                  summary: "Your subscription follows your Apple account; your archive does not.",
                  steps: [
                    "On a new Mac, or after reinstalling, press “Restore purchases” (subscription screen or Settings ▸ Subscription). The App Store confirms what your account holds.",
                    "Offline, the last verified state is kept until its own verified end (for example the end of the paid period). The app never extends access beyond what was verified and never removes still-valid access because the store could not be reached.",
                    "AI credit packs are kept by the AI service, not on the Mac: those bought with an AI plan stay with that plan; pay-as-you-go packs stay with the random AI account number the app set on them. After reinstalling or on another Mac, Restore purchases reads that number back from your App Store purchases and the balance appears again; if none can be found the app says so.",
                    "Your documents and the library stay on this Mac. Move them with a complete backup and the recovery key (Settings ▸ Your data)."
                  ],
                  controls: ["Restore purchases", "Complete backup"], destination: .settings, keywords: ["restore", "offline", "new mac", "reinstall", "credits"]),
        HelpTopic(id: "subscription-expiry", kind: .subscription, title: "After the trial or subscription ends",
                  summary: "Your work is never locked away or deleted by billing.",
                  steps: [
                    "Every case stays readable. Exports, complete backups, recovery, Help, the sample case and the privacy and erasure controls keep working.",
                    "Creating, editing and analysing — adding documents, starting a matter, running jobs, asking, writing in the case file, drafting, editing a hypotheses matrix — open the subscription screen instead of running. Nothing is changed by the refusal.",
                    "A payment that did not go through keeps access during Apple’s verified grace period; after it, the app says plainly that payment failed and what to do."
                  ],
                  destination: .settings, keywords: ["expired", "read-only", "lapsed", "grace", "billing"])
    ]

    // MARK: - Troubleshooting

    public static let troubleshooting: [HelpTopic] = [
        HelpTopic(id: "trouble-nothing-found", kind: .troubleshooting, title: "“The documents don’t say” when you believe they do",
                  summary: "The evidence gate found no supporting passage in the documents in scope.",
                  steps: [
                    "Check the case scope: press “Review new documents” in Professional Jobs and look at the counts, or add the file with “Add documents…” on the case — a document outside the scope is not read for this case.",
                    "Check Sources: a file that “could not be read” has no text to search; a scan with little text needs better OCR.",
                    "Try Search with the exact word or number; if Search finds it and Ask does not, the passage exists but does not support the question as asked — rephrase it.",
                    "Open Findings ▸ Missing Proof for what would be needed to establish the claim."
                  ],
                  controls: ["Review new documents", "Add documents…"], destination: .sources, keywords: ["no answer", "missing", "not found"]),
        HelpTopic(id: "trouble-case-map", kind: .troubleshooting, title: "The case map or case search shows an error, or something was not saved",
                  summary: "Every case map and case search error says what failed and one thing to do next, and keeps what you typed or moved on screen.",
                  steps: [
                    "“The case map could not be read”: choose “Refresh”. If it fails again, use “Case sections” — they hold the same records.",
                    "“Incomplete: … could not be read”: the named part is missing from the map, not empty. Choose “Refresh”; the rest of the map can be used meanwhile.",
                    "“The new position was not saved” or “The view was not saved”: the change stays on screen; choose “Try again”. Your saved views, links and records are unchanged.",
                    "“Not marked as seen”: nothing was reviewed either way; choose “Try again”.",
                    "A search that cannot be read is not run; “Use the repaired query” offers a repair when one exists. A search that stopped at its limit lists what it did not reach under “What was searched”.",
                    "A map that looks messy: “Reset view” resets the zoom, filters, hidden items and positions only — no case record, decision, link or saved view is changed."
                  ],
                  controls: ["Refresh", "Case sections", "Try again", "Use the repaired query", "Reset view"],
                  destination: .cases, keywords: ["case map", "error", "not saved", "failed", "incomplete", "retry", "case search"]),
        HelpTopic(id: "trouble-unread-protected", kind: .troubleshooting,
                  title: "A document was not read, has pages with no text, or needs a password",
                  summary: "“Where this came from” in the source inspector shows how a passage reached the case (the email it was attached to, the archive path it came from, the file you supplied), how each page was read, and whether the original is protected. No text on a page is never proof that the page holds nothing.",
                  steps: [
                    "Open the passage or document in the source inspector and read “Where this came from”: each line runs from the document up to the file that was actually received, with the date it was received.",
                    "Pages listed as “No text found” or “Recognised from an image” may hold material the text does not show. Choose “Re-read this document” to read the exact original again with the current reader, or “Open the original” to look at the page yourself.",
                    "“Needs a password”: choose “Enter password”, type it and choose “Open”. A readable copy is added, linked to the original, which is kept unchanged. The password is used once and is not saved or logged.",
                    "“Wrong password” lets you try again. “Protected in a way the app cannot open” (for example a password-protected Word file or an encrypted ZIP), “Damaged” and “Locked by the file system” each say what to do instead; the original is kept in every case."
                  ],
                  notes: ["A copy made from an original (an opened PDF, a converted image) shows “A copy made from …” with how it was made; the original shows its copies. Neither replaces the other."],
                  controls: ["Re-read this document", "Open the original", "Enter password", "Open"],
                  keywords: ["password", "protected", "encrypted", "locked", "OCR", "scanned", "blank page", "no text", "provenance", "attachment", "archive", "where did this come from", "copy", "converted"]),
        HelpTopic(id: "trouble-disabled", kind: .troubleshooting, title: "A button is greyed out",
                  summary: "A disabled control carries the reason and the remedy as its tooltip and in its accessibility description; empty screens say which of five things is true.",
                  steps: [
                    "Hover the control (or read it with VoiceOver): the reason — no documents in scope, nothing selected, a review not saved, no subscription, a hold in force — and the next safe action.",
                    "An empty screen distinguishes: no files added; files added but unreadable; files outside this case’s scope; evidence insufficient for the question; results waiting for review; an export blocked by a hold or an unverified citation.",
                    "A failure message says what failed, whether your work was saved, and the next safe action. Work in progress is saved as you go; a save that fails is named, not lost silently."
                  ],
                  keywords: ["disabled", "greyed", "empty", "cannot", "why"]),
        HelpTopic(id: "trouble-slow", kind: .troubleshooting, title: "Importing or answering is slow",
                  summary: "First indexing of a large archive, OCR of scans and transcription of recordings take the longest; answers are faster once indexing has finished.",
                  steps: [
                    "Evidence ▸ Reading progress shows what is still being read; its “Technical details…” shows the reading engine at work.",
                    "Settings ▸ Answering & modes ▸ File-type reading guide estimates time per 100 MB for each file type and system mode.",
                    "Switch off “Transcribe audio & video” (Settings ▸ Modules) for a faster import; recordings are then kept and can be transcribed later in Transcripts.",
                    "Background maintenance (on by default; Settings ▸ Background maintenance turns it off or makes it ask first) tidies summaries while the Mac is idle and stops the moment you return."
                  ],
                  controls: ["Transcribe audio & video"], destination: .live, keywords: ["performance", "slow", "indexing", "progress"])
    ]
}
