//
//  GuideContent.swift
//  Kalsmritikosh
//
//  User-facing guidance copy in one place — the Swift counterpart of
//  ReCreateHistory's guide.ts, so both products show the same options and
//  wording: the 5 home-screen personas, the per-screen guides, and the
//  epistemic-status glossary. Editing copy = editing this file.
//

import Foundation

/// A home-screen persona card — a use-case lens with example questions and the
/// screens that matter most for it.
struct GuidePersona: Identifiable, Sendable {
    let id: String
    let emoji: String
    let title: String
    let tagline: String
    let examples: [String]
    /// The destinations most useful for this persona + why.
    let keyScreens: [(dest: Destination, label: String, why: String)]
    let tips: [String]
}

enum GuideContent {
    static let personas: [GuidePersona] = [
        GuidePersona(
            id: "legal", emoji: "⚖️", title: "For Lawyers",
            tagline: "Build a defensible case chronology — every event linked to its source, every conflict preserved.",
            examples: [
                "Reconstruct the timeline of the contract between the parties",
                "What evidence shows when payment was due and when it was made?",
                "Which facts are contradicted across the documents?",
                "What obligations appear in the documents and is there proof they were fulfilled?"
            ],
            keyScreens: [
                (.findings, "Findings", "the case chronology by status, with review controls"),
                (.timeline, "Timeline", "filter events by date, entity, or kind"),
                (.assertions, "Assertions", "record your own claims with confidence levels")
            ],
            tips: [
                "An event marked “observed” came from a structured source (an email header, a timestamp). “Inferred” means indirect evidence only — treat it as a lead, not a fact.",
                "The report asserts only what the cited evidence supports; “Missing Proof” lists what would strengthen the case."
            ]
        ),
        GuidePersona(
            id: "investigation", emoji: "🔍", title: "For Investigators",
            tagline: "Who knew what, and when — connections, corroboration, and the gaps in the record.",
            examples: [
                "Who communicated with whom, and when did each exchange happen?",
                "What is the full timeline of events involving [person or company]?",
                "Which events rest on a single source with no corroboration?",
                "What happened in the weeks before [event]?"
            ],
            keyScreens: [
                (.dossier, "Dossier", "the complete profile of any person or organization"),
                (.explore, "Explore", "the connection graph between entities"),
                (.findings, "Findings", "proof status, contradictions, and evidence gaps")
            ],
            tips: [
                "Corroboration counts matter: “2 sources” means two documents state the same fact — and copies, forwards and shared wording count once, because shared text is not independent corroboration.",
                "Timeline gaps (months with no evidence) often point to what to collect next."
            ]
        ),
        GuidePersona(
            id: "journalism", emoji: "📰", title: "For Journalists",
            tagline: "Verify claims across a document dump — what is supported, what conflicts, what is missing.",
            examples: [
                "What claims do the documents make about [topic], and who asserted each?",
                "Which statements are corroborated by more than one source?",
                "Where do the sources contradict each other?",
                "What is the chronology of decisions described in these documents?"
            ],
            keyScreens: [
                (.findings, "Findings", "claims, contradictions, and missing evidence in one place"),
                (.search, "Search", "exact-phrase and semantic search across everything"),
                (.saved, "Saved", "bookmark the questions you will re-run as new documents arrive")
            ],
            tips: [
                "Answers are built only from your documents: if the documents don’t say it, the answer says so. Open the citation — the quotation is checked, but the document itself can be wrong.",
                "Re-ask saved questions after each new batch of documents — answers update as evidence grows."
            ]
        ),
        GuidePersona(
            id: "research", emoji: "🏺", title: "For Researchers",
            tagline: "Reconstruct past periods from archives — with honest uncertainty, not false precision.",
            examples: [
                "What is the chronological sequence of events described in the corpus?",
                "Which dates are uncertain or only approximately known?",
                "What sources mention [entity or place], and what do they say?",
                "Summarize what is known versus what is inferred about [topic]"
            ],
            keyScreens: [
                (.timeline, "Timeline", "date-precision-aware event view"),
                (.library, "Library", "browse documents, summaries, and distilled memories"),
                (.knowledge, "Knowledge", "corpus-wide statistics and entity breakdowns")
            ],
            tips: [
                "Date precision travels with every event — “derived” status means computed from stated facts.",
                "The Completeness screen shows how much of your corpus is actually indexed and searchable."
            ]
        ),
        GuidePersona(
            id: "general", emoji: "🧠", title: "For Everyone",
            tagline: "Your private, searchable memory — ask anything about your own documents.",
            examples: [
                "What did I agree to in my rental contract?",
                "When did I last correspond with [person] and about what?",
                "Summarize everything about [project or topic]",
                "What deadlines or amounts appear in my documents?"
            ],
            keyScreens: [
                (.ask, "Ask", "the fastest way to an answer"),
                (.search, "Search", "keyword and meaning-based lookup"),
                (.sources, "Sources", "manage what’s been read")
            ],
            tips: [
                "The answer card shows its classification — “Proven by direct evidence” means exactly that.",
                "Open Findings to see every fact by status — proven, inferred, contradicted, or missing."
            ]
        )
    ]

    /// Per-screen one-paragraph explainers (the Guide screen + info popovers).
    static let screenGuides: [(dest: Destination, title: String, body: String)] = [
        (.cases, "Cases — every investigation, intake to closure",
         "Your caseload: what needs you next is at the top (overdue tasks, untriaged cases, holds not acknowledged). Open a case for its file: intake and triage, the plan and allegations with the evidence for and against each, tasks with due dates, people and interviews with confirmed statements, exhibits, holds, redactions, your chronology and notes, and a log of everything done. You record each finding; the app keeps the record."),
        (.ask, "Ask — cited answers from your evidence",
         "Ask lives in Search (“Ask a question”, ⌘5) and in the case file (“Ask about this case”). With a case open, the question is asked in that case only; choose “Whole library” to ask across everything. Type a question in plain language. The answer is built only from your sources: every claim cites its evidence, the badge shows how strongly it is established, and anything your sources don’t cover is listed as a gap instead of being guessed. With \u{201C}Answer general questions too\u{201D} on (Settings), questions outside your documents get a separate block marked \u{201C}Not from your documents\u{201D} \u{2014} general knowledge from the on-device AI, no sources, may be wrong, and never part of your evidence or exports."),
        (.findings, "Findings — every fact by status",
         "Four tabs: Timeline (events labelled by how they are known, with accept/reject review), Evidence (extracted claims with citations), Contradictions (where sources disagree — both sides kept), and Missing Proof (what the record does not establish)."),
        (.history, "History — the evidence-backed narrative",
         "A readable reconstruction of what happened, composed from the dated events in your library, with every claim traceable to its source."),
        (.sources, "Sources — what the library knows",
         "Add folders and files here. Text extracts directly from PDF, Word, Excel/CSV, PowerPoint (PPTX), EPUB, email (EML, MBOX, Apple Mail, MSG, PST, NSF), HTML, Markdown, and text. ZIP, RAR and 7z archives are opened and read file by file within safety limits; a password-protected member is named, not read. Images and scans are read by OCR, so accuracy depends on the scan. With \u{201C}Transcribe audio & video\u{201D} on (the default), recordings are transcribed on-device while importing (Apple Speech, in the case's language, otherwise this Mac's), and scans are read in the case's language too — see \u{201C}The app's language\u{201D} for the known limits (Hindi and Arabic speech, Bengali and Tamil PDFs, handwriting). Without AI, the app's own picking-out of names, dates and facts is tuned for English: in other languages the text is kept and searchable, but they may be missed. Every file is hashed, parsed into cited evidence, and indexed; duplicates are detected. Anything unreadable is recorded honestly — never faked."),
        (.timeline, "Timeline — your documents as dated events",
         "Every dated fact extracted from your sources, in order. Filter by date range, entity, or event kind. Open an event to see its participants, source document, and causal links."),
        (.search, "Search — exact or by meaning",
         "With a case open, Search looks only in that case's documents (“This case”), word for word, and says what it could not search; choose “Whole library” to search everything — nothing widens by itself. In the whole library, keyword mode finds exact terms, names, and numbers. Semantic mode finds passages that mean the same thing even with different words (needs the on-device meaning index)."),
        (.explore, "Explore — the connection graph",
         "Pick a person or organization and see who and what it is connected to. Select any node to re-center on it."),
        (.dossier, "Dossier — everything about one entity",
         "Search for a person or organization to get its full profile: timeline of events, relationships, aliases, distilled memory, and when it first and last appears in your sources."),
        (.insights, "Insights — gaps, contradictions and patterns",
         "Auto-surfaced signals the library found: missing-evidence gaps, conflicts between sources, and recurring patterns worth a look."),
        (.knowledge, "Knowledge — the structured base",
         "People, organizations, projects, events, and distilled memory, with corpus-wide counts."),
        (.assertions, "Assertions — claims with their evidence",
         "Extracted subject-predicate-object claims, each carrying the specific evidence that backs it."),
        (.library, "Library — every document you’ve added",
         "Browse the source files, their summaries, and distilled memories."),
        (.completeness, "Completeness — how fully your archive is processed",
         "How much of your corpus is parsed, indexed, and searchable, with what remains."),
        (.convert, "Convert — files between formats",
         "Read PDF/Office/images/audio and write txt, md, json, html, csv, pdf, rtf, docx, xlsx, png.")
    ]

    /// Glossary of the epistemic statuses (hover / info tips).
    static let glossary: [(term: String, definition: String)] = [
        ("Observed", "Directly visible in a structured source — an email header, a log entry, a timestamp. Highest trust."),
        ("Asserted", "Stated in a document’s text with an explicit date. True that it was said; the statement itself may still be wrong."),
        ("Derived", "Computed deterministically from stated facts (e.g. invoice date + 30-day term)."),
        ("Inferred", "Reconstructed from indirect evidence only (e.g. a file’s modification time). A lead, not a fact."),
        ("Contradicted", "Another source states a conflicting version. Both sides are preserved — check Contradictions."),
        ("Corroborated", "The same fact appears in two or more independent source documents."),
        ("Confidence", "The evidence gate’s own grading of how well the passages support this item, from 0 to 100. Not calibrated until validated on your archive: read 80 as “stronger than 60”, not as “right four times in five” — check the citations."),
        ("Citation", "The exact source (file, page, row) a statement came from. Open it to verify."),
        ("Missing Proof", "Evidence that would be needed to establish a claim but is absent from your sources.")
    ]

    /// Plain-language glossary of the OPTIONS and JARGON beyond the evidence
    /// statuses above — the buttons a user presses and the words the app uses.
    /// Each group renders under its own heading in the Guide. Kept in step with
    /// docs/GLOSSARY.md; edit both together.
    /// "Buttons & options" items, built imperatively because the cloud toggle
    /// exists only in dev builds (sixteenth review) — the Release guide must
    /// not document a control that isn't there, and `#if` cannot appear
    /// inside a collection literal.
    private static var buttonsAndOptionsItems: [(term: String, definition: String)] {
        var items: [(term: String, definition: String)] = [
            ("Ingest", "Reading and filing your documents into searchable, dated, cited facts. Runs automatically when you add files — you don't press anything."),
            ("Distill memory", "Sums up where each main person and company stands right now, from all their scattered mentions. Optional; the app answers fine without it."),
            ("Background maintenance", "Lets the app tidy summaries and memory while your Mac is idle, and stop the moment you return. On by default; choose Off or Ask first in Settings ▸ Background maintenance.")
        ]
        // O-3 — Private is the default; Online is opt-in with the user's own key.
        items.append(("Private / Online", "Private (the default) runs everything on your Mac and makes no connection. Online is optional: Settings → Modules → Connection, with an AI plan (AI Included, AI Pro or Highest Precision) or your own Anthropic (Claude) key. You see what will be sent first, a badge shows while it is on, and one click returns to Private."))
        items.append(("Modules", "Every feature is a switch in Settings → Modules. Switched-off features disappear; stand-alone tools appear in the sidebar Tools menu while switched on."))
        #if DEBUG
        items.append(("Allow cloud providers (dev builds)", "Dev-only toggle for developer cloud testing; separate from Online mode."))
        #endif
        items.append(("Keep each email thread as one document", "Treats a whole email reply-chain as one item instead of one per message — cleaner memory. Needs a re-import to take effect."))
        items.append(("Show low-quality names in results", "Also shows the shaky, low-trust items. Off = cleaner answers; on = see everything, including weak guesses."))
        return items
    }

    static let termGroups: [(title: String, symbol: String, items: [(term: String, definition: String)])] = [
        ("Buttons & options", "slider.horizontal.3", buttonsAndOptionsItems),
        ("What the app stores", "tray.full", [
            ("Library", "The app's structured memory — the one database where every fact, date, person, and source lives. The intelligence is here, not in the AI model."),
            ("Document", "One file (or email) after the app has read it."),
            ("Passage", "A small slice of a document, so search and the AI can handle it a piece at a time."),
            ("Entity", "A real-world thing the app recognizes: a person, company, place, phone number, or amount. Spellings and aliases are combined into one. Every merge is listed under Knowledge \u{2192} Merged and can be undone with Unmerge; nothing is deleted."),
            ("Event", "A dated thing that happened (\"invoice sent on 4 May\"), placed on your Timeline."),
            ("Relationship", "A link between two entities (\"Person A works at Company B\"), shown in the connection graph."),
            ("Distilled memory", "A one-paragraph \"where things stand now\" for a person or company, rolled up from all their mentions and updated over time. Also called the subject's state."),
            ("Assertion", "A single claim in subject–verb–object form (\"Contract → signed by → Party X\"), each carrying the evidence that backs it."),
            ("Provenance", "The paper trail — exactly where in which file each fact came from. It's what makes every answer verifiable.")
        ]),
        ("Finding answers", "magnifyingglass", [
            ("Keyword search", "Finds exact words, names, and numbers. Use it when you know the exact term."),
            ("Semantic search", "Finds passages that mean the same thing even in different words. Use it when you remember the idea, not the wording."),
            ("Reconstruct", "Rebuilds the story of what happened, in order, from your dated events — with every claim traceable to its source."),
            ("Evidence gate", "Before showing an answer the app decides: show it, soften it, refuse, or flag a conflict — based on how good the evidence is. It won't overclaim.")
        ]),
        ("Speed vs. depth", "gauge.with.dots.needle.67percent", [
            ("Ledger mode", "Fastest: rule-based reading and indexing with almost no AI at import. The default — you can search right away."),  // jargon-ok: the name of the reading mode
            ("Hot / Warm / Cold", "Reads everything lightly, then spends extra AI effort only on the important (\"hot\") part."),
            ("Full AI", "Runs the AI over every slice of every document. Deepest, but can take hours on big archives."),
            ("Quality costs time", "Deeper analysis takes longer. The app defaults to fast and on-device (Private mode), and lets you opt into more depth."),
            ("OCR", "Reads text out of scanned pages and photos. Slower; used automatically for scans and images."),
            ("Transcription", "Turns audio and video into text on this Mac (Apple Speech, in the case's language, otherwise this Mac's; Hindi comes out in Latin letters, and Arabic only on a Mac that has an Arabic recogniser). Runs while importing when \u{201C}Transcribe audio & video\u{201D} is on in Settings \u{2192} Modules (the default); with it off, recordings are kept and can be transcribed later in Transcripts. A transcript is what the speech model heard, not a certified record.")
        ]),
        // W4-8 — switcher map; full page in docs/COMING_FROM_DEVONTHINK.md.
        ("Coming from DEVONthink", "arrow.left.arrow.right", [
            ("Your database", "Tools → Import a DEVONthink database reads the documents stored in a .dtBase2 where they are, and turns Finder tags into tags. Groups are not read; add indexed folders in Sources."),
            ("Groups", "Use tags, saved searches or case slices — a document can carry many tags."),
            ("Saved searches / rules", "Tools → Documents → Saved searches. Saved searches stay up to date; with “Automatic rules” on (Settings → Modules), a rule is saved only after a dry run."),
            ("See Also", "Source counts and near-duplicates: how many documents an answer cites and which are copies of one another. A count is not an assessment — review each source."),
            ("Annotations", "Highlights and notes, stored beside the source and never written into it."),
            ("Item links", "kalsmritikosh:// links open the exact passage."),  // jargon-ok: the app's link scheme, as typed
            ("Stamps / Bates", "Tools → Legal review → Production sets: Bates PDFs, load files and the privilege log. Legal holds are always in Tools → Legal holds."),
            ("Sync", "None, by design. Your archive stays on this Mac; move it with a complete backup and its recovery key."),
            ("AI chat", "Ask answers only from your documents, each claim cited; conflicts are shown, never averaged.")
        ]),
        // RC-2 — the 1.2 roadmap, linked from Help (direction, not dates).
        ("What's next (1.2)", "map", [
            ("Multilingual archives", "One semantic index that understands your documents' own languages — no translate-to-English shortcut."),
            ("Deeper story review", "Approve, correct, or reject story beats inline; your review feeds the next reconstruction."),
            ("More formats", "PowerPoint 97\u{2013}2003 (PPT) and Keynote, which are kept but not read today."),
            ("Better transcription", "On-demand transcription improvements for long audio and video."),
            ("The promise that doesn't change", "Private mode stays the default: your documents are read on this Mac, and nothing is sent anywhere unless you turn on Online mode and approve each send.")
        ])
    ]
}
