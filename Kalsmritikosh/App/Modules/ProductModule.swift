//
//  ProductModule.swift
//  Kalsmritikosh
//
//  W0-M — the PRODUCT MODULE MATRIX (owner request 2026-10-15: "implement it as
//  module matrix so it will be easy on and off"). Every switchable feature of the
//  beat-DEVONthink plan (docs/BEAT_DEVONTHINK_FINAL_TODO.md) is one case here, with
//  its plan ID, its own persisted switch, declared dependencies and gates.
//
//  It sits beside KnowledgeModule (ledger/answer internals) rather than inside it:
//  product features span UI, routing and export, and KnowledgeModule's exhaustive
//  switches are pinned by tests. Settings ▸ Modules lists both.
//
//  Rules (mirroring KnowledgeModule and mailin's activation matrix):
//   * A module whose code has not landed is never on, whatever is stored.
//   * Built modules default ON (owner instruction 2026-11-15: "All preview should be active, and all
//     tracker should be active as well, no surprise"). The only modules that default OFF are listed in
//     `ProductModule.offByDefault`, each with its reason (docs/FEATURE_SWITCHES.md; FeatureSwitchDefaultsTests).
//   * Off means dormant, never destructive — `whenOff` says what survives.
//   * Dependencies and gates are declared, and a greyed switch names the reason.
//   * Online modules run only in Online mode AND when this build bundles the
//     network helper (see ConnectivityMode); the main app never gains network.
//   * Some guarantees are deliberately NOT switchable (see `ModuleInvariant`).
//

import Foundation

nonisolated public enum ProductModule: String, CaseIterable, Sendable, Identifiable {
    // Wave 1 — table stakes
    case advancedSearchSyntax, searchCoverageBadge, signedReceipts, userTags, deepLinks,
         shortcutsActions, commandPalette, ledgerRelocation, importQueue
    // Wave I — innovation
    case proofBundles, gapMap, corroborationMeter, devilsAdvocate, timeTravel,
         liveFactCheck, archiveSelfScore, leastDataOnline, statementDrift, caseSlices,
         answerPath, livingDossiers
    // Wave 2 — evidence depth
    case annotations, emailAuthenticity, specPSTReader, nearDuplicates, legalProduction,
         exportFormats, appLock, byteRangeItems
    // Wave 3 — beat DEVONthink by a mile
    case devonthinkImport, sendToDevonthink, timelineGraph, proactiveAlerts,
         smartCollections, captureExtensions, spotlightIndex
    // Wave N — market gaps
    case issueChronology, communicationAnalysis, watchlists, reviewCoding, studioOutputs,
         menuBarAsk, imageIntelligence, locationMap, notesImport, onlinePIIMasking,
         questionMonitors, customEntityTypes, riskScore
    // Wave 4 — breadth
    case ocrUpgrade, extraParsers, mailRecovery, teamReview
    // Wave O — online
    case onlineAnswers
    // Wave P — using the app on its own
    case writtenNotes
    // Wave X — the last DEVONthink gaps, offline (docs/PARITY_SIX_TODO.md)
    case userGroups, filingSuggestions, richDocuments, folderSync
    // Investigation focus (docs/INVESTIGATION_FOCUS_TODO.md A5)
    case contentCreatorPersona

    public var id: String { rawValue }

    /// Companion positioning (owner decision 2026-10-15): Kalsmritikosh works beside DEVONthink —
    /// it fills DEVONthink's gaps and adds its own evidence features. Modules whose feature
    /// DEVONthink already has stay OFF until the person turns them on, and no role preset
    /// switches them on. Since 2026-11-15 the defaults no longer follow this rule (owner instruction: every
    /// built feature on; Investigations Made Easy is the main app, 2026-10-23): the set only keeps presets
    /// from switching these on again after the person turned one off.
    public static let alsoInDevonthinkSet: Set<ProductModule> = [
        .advancedSearchSyntax, .userTags, .deepLinks, .shortcutsActions, .ledgerRelocation,
        .annotations, .exportFormats, .appLock, .smartCollections, .captureExtensions,
        .spotlightIndex, .timelineGraph, .notesImport, .menuBarAsk, .customEntityTypes,
        .ocrUpgrade, .extraParsers, .writtenNotes, .userGroups, .filingSuggestions,
        .richDocuments, .folderSync
    ]

    public var alsoInDevonthink: Bool { Self.alsoInDevonthinkSet.contains(self) }

    /// Everything that describes one module, in one place.
    public struct Spec: Sendable {
        public let planID: String
        public let group: String
        public let title: String
        public let detail: String
        /// What still exists when the module is switched off.
        public let whenOff: String
        public var implemented: Bool = false
        public var defaultEnabled: Bool = false
        public var requiresOnline: Bool = false
        public var requiresAI: Bool = false
        public var dependsOn: [ProductModule] = []
        /// Built but not yet verified on real data or hardware: unavailable unless
        /// "Show preview features" is on, and never part of a role preset.
        public var preview: Bool = false
    }

    public var spec: Spec {
        switch self {
        // ── Wave 1 ───────────────────────────────────────────────────────
        case .advancedSearchSyntax:
            return Spec(planID: "W1-1", group: "Search & organise", title: String(localized: "module.advancedSearchSyntax.title", defaultValue: "Advanced search syntax", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "AND, OR, NOT, \"exact phrase\", NEAR/5, wildcards and field filters such as from:, date:, type:, tag: and entity:. An operator the app does not understand is reported, never silently treated as a word.",
                        whenOff: "Plain keyword search, as before.",
                        implemented: true, defaultEnabled: true)
        case .searchCoverageBadge:
            return Spec(planID: "W1-2", group: "Search & organise", title: String(localized: "module.searchCoverageBadge.title", defaultValue: "Search coverage badge", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Under every result list: which fields matched and how much of the archive was searchable for this query, naming any source still being indexed.",
                        whenOff: "Results only; coverage is still recorded.",
                        implemented: true, defaultEnabled: true)
        case .signedReceipts:
            return Spec(planID: "W1-3", group: "Evidence & proof", title: String(localized: "module.signedReceipts.title", defaultValue: "Signed import and export receipts", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Every import and export ends in a receipt listing what was read or written with its hashes, signed with this Mac's key so a changed byte or a different signer fails verification.",
                        whenOff: "Unsigned receipts as before.",
                        implemented: true, defaultEnabled: true)
        case .userTags:
            return Spec(planID: "W1-4", group: "Search & organise", title: String(localized: "module.userTags.title", defaultValue: "Tags", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Tag documents, facts and entities; use a tag as a search or question scope. Tags are your organisation only — they never change what the evidence says.",
                        whenOff: "Tags are hidden but kept; turning this back on restores them.",
                        implemented: true, defaultEnabled: true)
        case .deepLinks:
            return Spec(planID: "W1-5", group: "Integration", title: String(localized: "module.deepLinks.title", defaultValue: "Links to passages (kalsmritikosh://)", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Copy a link to a document, an exact passage, a citation or a saved answer and paste it into any app; opening it jumps to that place, or says plainly that it is no longer in this archive.",
                        whenOff: "Links are not offered; existing links show a 'links are off' message.",
                        implemented: true, defaultEnabled: true)
        case .shortcutsActions:
            return Spec(planID: "W1-6", group: "Integration", title: String(localized: "module.shortcutsActions.title", defaultValue: "Shortcuts actions", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Ask, Search, Add a folder, Open a source and Export a dossier from the Shortcuts app or the command line, and ask, search, add files and open links from AppleScript.",
                        whenOff: "Actions refuse with a message to turn them on.",
                        implemented: true, defaultEnabled: true)
        case .commandPalette:
            return Spec(planID: "W1-7", group: "Integration", title: String(localized: "module.commandPalette.title", defaultValue: "Command palette", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Reach every screen and main action from one search box (⌘K); press ? for the list of keyboard shortcuts. This existed before the module matrix, so it is on by default.",
                        whenOff: "Menus and toolbar only; ⌘K does nothing.",
                        implemented: true, defaultEnabled: true)
        case .ledgerRelocation:
            return Spec(planID: "W1-8", group: "Storage", title: String(localized: "module.ledgerRelocation.title", defaultValue: "Move the ledger to another disk", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Copy the ledger to an external disk, verify the copy by hash, then use it from there; the app says clearly when the disk is not connected.",
                        whenOff: "Boot uses the copy on this Mac; a copy on another disk is left in place.",
                        implemented: true, defaultEnabled: true)
        case .importQueue:
            return Spec(planID: "W1-9", group: "Storage", title: String(localized: "module.importQueue.title", defaultValue: "Import queue", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "See pending, running and finished imports; pause, resume, stop one source or reorder. Resuming never processes a record twice.",
                        whenOff: "Imports run in the order added, with progress in the toolbar.",
                        implemented: true, defaultEnabled: true)

        // ── Wave I ───────────────────────────────────────────────────────
        case .proofBundles:
            return Spec(planID: "I-1", group: "Evidence & proof", title: String(localized: "module.proofBundles.title", defaultValue: "Proof bundles", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Export an answer as one signed file with every quote, its exact location and the fingerprint of each source. Anyone can check it offline with the included verifier page, without this app.",
                        whenOff: "Answers export as before, without a bundle.",
                        implemented: true, defaultEnabled: true)
        case .gapMap:
            return Spec(planID: "I-2", group: "Investigation", title: String(localized: "module.gapMap.title", defaultValue: "What is missing", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Shows items your documents imply should exist but are absent: a missing number in a series, a missing month, a reply to an email you do not have, a referenced attachment. Each gap states the pattern behind it and is never presented as fact.",
                        whenOff: "The existing Insights gap list stays; the grouped map and per-answer gaps are hidden.",
                        implemented: true, defaultEnabled: true)
        case .corroborationMeter:
            return Spec(planID: "I-3", group: "Evidence & proof", title: String(localized: "module.corroborationMeter.title", defaultValue: "Source counts", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Beside each answer: how many documents it cites, how many of them are copies or forwards of another cited document (they count once), and how many could not be told apart. Counting is not assessing — separate documents can still repeat one original account, so the count says nothing about truth; review each source yourself.",
                        whenOff: "Citations only.",
                        implemented: true, defaultEnabled: true)
        case .devilsAdvocate:
            return Spec(planID: "I-4", group: "Evidence & proof", title: String(localized: "module.devilsAdvocate.title", defaultValue: "Look for contradicting evidence", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Before an answer is shown, the app searches your archive for evidence against it and reports either the conflict, with both sources, or how many sources it checked.",
                        whenOff: "Contradictions are shown only when they are found during the normal search.",
                        implemented: true, defaultEnabled: true)
        case .timeTravel:
            return Spec(planID: "I-5", group: "Investigation", title: String(localized: "module.timeTravel.title", defaultValue: "Filter by document date", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Ask again using only documents whose file date is on or before a chosen day, and see which later-dated documents change the answer. This filters by the documents' own dates; it does not show what anyone knew on that day.",
                        whenOff: "Answers always use all evidence.",
                        implemented: true, defaultEnabled: true)
        case .liveFactCheck:
            return Spec(planID: "I-6", group: "Writing", title: String(localized: "module.liveFactCheck.title", defaultValue: "Fact-check my writing", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Write or paste a draft and each sentence is checked against your evidence after you pause: supported (with the source), contradicted (with the conflicting sentence) or unsupported.",
                        whenOff: "The fact-check tool is hidden.",
                        implemented: true, defaultEnabled: true)
        case .archiveSelfScore:
            return Spec(planID: "I-7", group: "Diagnostics", title: String(localized: "module.archiveSelfScore.title", defaultValue: "Archive self-test (diagnostic)", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "A troubleshooting check under Settings ▸ Advanced ▸ Diagnostics: the app asks itself questions whose answers your ledger already states, plus questions it must refuse, and reports how many it got right. The questions come from the same archive, so the result is not a measure of real-world accuracy and is not shown with answers.",
                        whenOff: "No self-test runs.",
                        implemented: true)
        case .leastDataOnline:
            return Spec(planID: "I-8", group: "Online (your own key)", title: String(localized: "module.leastDataOnline.title", defaultValue: "Send the least data", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Answers the ledger can give without AI never go online; for the rest, a daily limit on bytes sent (lower it to zero to send nothing), with every send measured and logged.",
                        whenOff: "Online answers send the passages the question needs, every send logged; no daily limit. No case document is sent until you allow AI for that case (questions inside an allowed case go without a further prompt).",
                        implemented: true, requiresOnline: true, dependsOn: [.onlineAnswers])
        case .statementDrift:
            return Spec(planID: "I-9", group: "Investigation", title: String(localized: "module.statementDrift.title", defaultValue: "How an account changed", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "For one person, line up everything they said or wrote about a topic in date order and flag where dates, amounts, who was present or denials changed, with both quotes.",
                        whenOff: "Contradictions between documents only.",
                        implemented: true, defaultEnabled: true)
        case .caseSlices:
            return Spec(planID: "I-10", group: "Sharing", title: String(localized: "module.caseSlices.title", defaultValue: "Signed case slices", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Share a redacted, signed, read-only part of a case as one file that another Mac can open and verify. No server.",
                        whenOff: "Work products export as documents only.",
                        implemented: true, defaultEnabled: true, dependsOn: [.userTags])
        case .answerPath:
            return Spec(planID: "I-11", group: "Evidence & proof", title: String(localized: "module.answerPath.title", defaultValue: "How this answer was found", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "For every answer, which kinds of search ran, what each found, what the evidence check kept or dropped and why, and how many AI calls were used.",
                        whenOff: "The answer and its citations only.",
                        implemented: true, defaultEnabled: true)
        case .livingDossiers:
            return Spec(planID: "I-12", group: "Investigation", title: String(localized: "module.livingDossiers.title", defaultValue: "Living dossiers", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "A profile per person or organisation that updates after each import, with 'what changed since you last looked'.",
                        whenOff: "Dossiers are built when opened, without the since-last-time strip.",
                        implemented: true, defaultEnabled: true)

        // ── Wave 2 ───────────────────────────────────────────────────────
        case .userGroups:
            return Spec(planID: "X-2", group: "Search & organise", title: String(localized: "module.userGroups.title", defaultValue: "Your own folders", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Arrange documents in groups and sub-groups of your own. One document can sit in several groups at once without being copied. Search or ask inside a group with group:Name. Optionally build groups from a source folder's sub-folders — files on disk are never moved.",
                        whenOff: "Groups are hidden but kept, with their members.",
                        implemented: true, defaultEnabled: true)
        case .filingSuggestions:
            return Spec(planID: "X-1", group: "Search & organise", title: String(localized: "module.filingSuggestions.title", defaultValue: "See Also and filing suggestions", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "For any document: the documents most like it, and the groups and tags it most resembles, computed on this Mac from the documents' own meaning. Suggestions only — nothing is filed until you choose.",
                        whenOff: "No suggestions; groups and tags work as before.",
                        implemented: true, defaultEnabled: true, dependsOn: [.userGroups])
        case .richDocuments:
            return Spec(planID: "X-3", group: "Writing", title: String(localized: "module.richDocuments.title", defaultValue: "Rich text notes and PDF marks", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Write notes in rich text as well as Markdown, and highlight, underline, strike out or comment on PDFs. Marks are kept beside the PDF — the original file is never changed — and you can export an annotated copy.",
                        whenOff: "Rich notes and PDF marks are hidden but kept.",
                        implemented: true, defaultEnabled: true)
        case .contentCreatorPersona:
            return Spec(planID: "IF-A5", group: "Personas", title: String(localized: "module.contentCreatorPersona.title", defaultValue: "Content creator persona (retired)", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Retired from the investigation product: the Content creator persona and its Publish Package studio, kept so earlier saved publish packages stay readable. The creator's pre-publish disclosure check lives in Compliance (Endorsement & disclosure review).",
                        whenOff: "The persona and its studio are hidden; saved publish packages are kept and return when this is turned on.",
                        implemented: true)
        case .folderSync:
            return Spec(planID: "X-5", group: "Storage", title: String(localized: "module.folderSync.title", defaultValue: "Sync through a folder", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Keep your notes, tags, groups, highlights, PDF marks and the files you added inside the app in step between your Macs and your iPhone or iPad, through a folder you choose (iCloud Drive, Dropbox, a shared or USB disk). Everything in the folder is encrypted with a passphrase you set; the app itself makes no connection — the folder's own service moves the files.",
                        whenOff: "Nothing is written to or read from the sync folder; everything stays on this Mac.",
                        implemented: true)
        case .writtenNotes:
            return Spec(planID: "P-2", group: "Writing", title: String(localized: "module.writtenNotes.title", defaultValue: "Your own notes", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Write and edit notes in Markdown inside the app. Each note is read into your archive like any document, so you can search it and ask about it. Every save keeps the earlier version, which you can restore.",
                        whenOff: "Notes are hidden but kept, with their versions; what the archive learned from them stays.",
                        implemented: true, defaultEnabled: true)
        case .annotations:
            return Spec(planID: "W2-1", group: "Writing", title: String(localized: "module.annotations.title", defaultValue: "Highlights and notes", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Highlight and annotate any passage. Notes are stored beside the source, never written into it, and count as your own confirmed or corrected evidence.",
                        whenOff: "Highlights are hidden but kept.",
                        implemented: true, defaultEnabled: true)
        case .emailAuthenticity:
            return Spec(planID: "W2-2", group: "Email evidence", title: String(localized: "module.emailAuthenticity.title", defaultValue: "Email authenticity checks", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Checks DKIM and ARC signatures and S/MIME, and reads hidden time values in message identifiers. No internet lookups: keys come from the message or from you.",
                        whenOff: "Emails are read as before; no authenticity result.",
                        implemented: true, defaultEnabled: true)
        case .specPSTReader:
            return Spec(planID: "W2-3", group: "Email evidence", title: String(localized: "module.specPSTReader.title", defaultValue: "Outlook PST reader (MS-PST)", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Reads Outlook PST and OST files by Microsoft's published format: every folder, message, recipient and attachment.",
                        whenOff: "The current PST reader is used.",
                        implemented: true, defaultEnabled: true)
        case .nearDuplicates:
            return Spec(planID: "W2-4", group: "Search & organise", title: String(localized: "module.nearDuplicates.title", defaultValue: "Near-duplicates", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Links drafts, forwards and re-saved copies as versions of one another. Nothing is merged or deleted.",
                        whenOff: "Exact duplicates only.",
                        implemented: true, defaultEnabled: true)
        case .legalProduction:
            return Spec(planID: "W2-5", group: "Legal", title: String(localized: "module.legalProduction.title", defaultValue: "Production sets", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Bates-numbered production sets with slip sheets, a privilege log and Concordance/Relativity load files.",
                        whenOff: "No Bates numbering or load files. Legal holds are part of the core (Tools ▸ Legal holds): they can be created and released, and they block forgetting and erasing, with this switched off.",
                        implemented: true, defaultEnabled: true)
        case .exportFormats:
            return Spec(planID: "W2-6", group: "Sharing", title: String(localized: "module.exportFormats.title", defaultValue: "More export formats", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Specialist interchange formats for the timeline, entities and sources: mbox and EML of the original emails, TIFF page images, Excel, Markdown, JSON and HTML, with a check before export.",
                        whenOff: "Core exports stay: case reports in PDF, Word and CSV from the case file, and the timeline, entities and sources as CSV, Word or PDF from Tools ▸ Export.",
                        implemented: true, defaultEnabled: true)
        case .appLock:
            return Spec(planID: "W2-7", group: "Storage", title: String(localized: "module.appLock.title", defaultValue: "Lock with Touch ID", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Lock the app when the Mac sleeps or the screen locks, and when you come back after more than 5 minutes away; unlock with Touch ID or your Mac password. This controls who can open the app; separately, the ledger database is always encrypted on disk (AES-256, key in this Mac's Keychain), and copies of original files kept in the evidence vault are encrypted with a key derived from it.",
                        whenOff: "No app lock; the Mac's own login protects the data.",
                        implemented: true)
        case .byteRangeItems:
            return Spec(planID: "W2-8", group: "Storage", title: String(localized: "module.byteRangeItems.title", defaultValue: "Very large items", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "A message or record larger than the per-record budget is read by byte range: only its leading part is decoded (memory stays flat), indexed with the exact byte range and marked partial, instead of being recorded as failed.",
                        whenOff: "Very large items are recorded as too large.",
                        implemented: true, defaultEnabled: true)

        // ── Wave 3 ───────────────────────────────────────────────────────
        case .devonthinkImport:
            return Spec(planID: "W3-1", group: "Integration", title: String(localized: "module.devonthinkImport.title", defaultValue: "Import a DEVONthink database", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Read the files stored in a DEVONthink database in place, keeping its groups as collections and its tags. Nothing is written into the database.",
                        whenOff: "DEVONthink databases are not recognised.",
                        implemented: true)
        case .sendToDevonthink:
            return Spec(planID: "W3-2", group: "Integration", title: String(localized: "module.sendToDevonthink.title", defaultValue: "Send to DEVONthink", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Send an answer to DEVONthink as a Markdown note with a link back to each quoted passage; when DEVONthink is not installed the note is shown in Finder.",
                        whenOff: "Not offered.",
                        implemented: true)
        case .timelineGraph:
            return Spec(planID: "W3-3", group: "Investigation", title: String(localized: "module.timelineGraph.title", defaultValue: "Timeline and relationship views", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "An interactive timeline and a graph of people and organisations; every point and line opens its evidence.",
                        whenOff: "Lists only.",
                        implemented: true, defaultEnabled: true)
        case .proactiveAlerts:
            return Spec(planID: "W3-4", group: "Investigation", title: String(localized: "module.proactiveAlerts.title", defaultValue: "Alerts", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Tells you when a new document contradicts what the ledger said, fills or opens a gap, or mentions someone you watch.",
                        whenOff: "No alerts; contradictions still appear in answers.",
                        implemented: true, defaultEnabled: true)
        case .smartCollections:
            return Spec(planID: "W3-5", group: "Search & organise", title: String(localized: "module.smartCollections.title", defaultValue: "Automatic rules", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Rules such as 'when a document from this sender arrives, tag it' that run on every new batch. Rules show a dry run first.",
                        whenOff: "Saved searches stay part of the core (Tools ▸ Documents ▸ Saved searches); rules are kept but do not run.",
                        implemented: true, defaultEnabled: true)
        case .captureExtensions:
            return Spec(planID: "W3-6", group: "Integration", title: String(localized: "module.captureExtensions.title", defaultValue: "Import from iPhone or iPad", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "File ▸ Import from iPhone or iPad takes a photo or scans a document with a nearby iPhone or iPad and puts it into the intake. (“Save to Investigations Made Easy” in the Share and Services menus — files, selected text and web addresses, with a custody record — is part of the core.) Nothing is downloaded — to keep a whole page, save it as PDF or web archive and share that.",
                        whenOff: "“Save to Investigations Made Easy” in the Share and Services menus stays part of the core unless you switched this off yourself; importing from an iPhone or iPad is off.",
                        implemented: true, defaultEnabled: true)
        case .spotlightIndex:
            return Spec(planID: "W3-7", group: "Integration", title: String(localized: "module.spotlightIndex.title", defaultValue: "Show in Spotlight", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Make document titles and summaries findable from Spotlight. This copies that text into macOS's own search index, so it is off by default.",
                        whenOff: "Nothing is given to Spotlight, and any earlier entries are removed.",
                        implemented: true)

        // ── Wave N ───────────────────────────────────────────────────────
        case .issueChronology:
            return Spec(planID: "N-1", group: "Legal", title: String(localized: "module.issueChronology.title", defaultValue: "Issues and chronology", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Tag facts and events with the issues of a matter, read the chronology by issue and draft a statement of facts or deposition outline in which every sentence is cited.",
                        whenOff: "Chronology without issues.",
                        implemented: true, defaultEnabled: true)
        case .communicationAnalysis:
            return Spec(planID: "N-2", group: "Email evidence", title: String(localized: "module.communicationAnalysis.title", defaultValue: "Who talks to whom", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "A communication graph with message counts and volume over time, and a marker on any reply whose original message is not in your archive.",
                        whenOff: "Threads only.",
                        implemented: true, defaultEnabled: true)
        case .watchlists:
            return Spec(planID: "N-3", group: "Investigation", title: String(localized: "module.watchlists.title", defaultValue: "Watchlists", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Paste or import a list of names, phone numbers and email addresses and screen it against the whole archive or one case: per term, the documents and mentions found as a named entity (including other spellings) or as words in the text, the terms with no match, a passage per document that opens its source, and a CSV export.",
                        whenOff: "Lists are kept but not matched.",
                        implemented: true, defaultEnabled: true)
        case .reviewCoding:
            return Spec(planID: "N-4", group: "Legal", title: String(localized: "module.reviewCoding.title", defaultValue: "Review coding", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Mark documents responsive, privileged or hot; suggestions learn from your choices and show why. Suggestions never change the evidence.",
                        whenOff: "No coding.",
                        implemented: true, defaultEnabled: true)
        case .studioOutputs:
            return Spec(planID: "N-5", group: "Writing", title: String(localized: "module.studioOutputs.title", defaultValue: "Briefings, FAQs and mind maps (retired)", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Retired from the investigation product: generic briefing, FAQ, mind-map and spoken-briefing outputs. Kept only so earlier users can still make them; the cited case report and chronology are in the case file.",
                        whenOff: "Not offered. Files made earlier are yours and are not touched.",
                        implemented: true)
        case .menuBarAsk:
            return Spec(planID: "N-6", group: "Integration", title: String(localized: "module.menuBarAsk.title", defaultValue: "Ask from anywhere", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "A menu-bar panel reachable from any app: ask or search, and the answer opens in the main window with its sources. (A system-wide keyboard shortcut would need Accessibility permission, which the app does not request.)",
                        whenOff: "Ask from the main window only.",
                        implemented: true, defaultEnabled: true)
        case .imageIntelligence:
            return Spec(planID: "N-7", group: "Investigation", title: String(localized: "module.imageIntelligence.title", defaultValue: "Similar images", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Find copies and crops of a photo across your archive, on this Mac. Face grouping is not part of this version.",
                        whenOff: "Images are searchable by their text only.",
                        implemented: true, defaultEnabled: true)
        case .locationMap:
            return Spec(planID: "N-8", group: "Investigation", title: String(localized: "module.locationMap.title", defaultValue: "Places", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Photo locations and addresses found in documents: a list with coordinates and an offline plot on a latitude/longitude grid. Nothing is looked up online; in Online mode a place can be handed to Apple Maps.",
                        whenOff: "Not shown.",
                        implemented: true, defaultEnabled: true)
        case .notesImport:
            return Spec(planID: "N-9", group: "Integration", title: String(localized: "module.notesImport.title", defaultValue: "Import notes apps", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Read Obsidian vaults (links between notes become relations), Notion exports and notes exported from Apple Notes.",
                        whenOff: "These folders import as plain files.",
                        implemented: true, defaultEnabled: true)
        case .onlinePIIMasking:
            return Spec(planID: "N-10", group: "Online (your own key)", title: String(localized: "module.onlinePIIMasking.title", defaultValue: "Mask personal details before sending", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Before anything goes online, names, emails, phone numbers, addresses, ID and account numbers are replaced with placeholders; the answer is restored on your Mac.",
                        whenOff: "Passages are sent unmasked. No case document is sent until you allow AI for that case (questions inside an allowed case go without a further prompt); every send is logged.",
                        implemented: true, requiresOnline: true, dependsOn: [.onlineAnswers])
        case .questionMonitors:
            return Spec(planID: "N-11", group: "Investigation", title: String(localized: "module.questionMonitors.title", defaultValue: "Watch a question", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Pin a question; after each import it is asked again and you are told when the answer, its sources or a contradiction changes, with the old and new answers.",
                        whenOff: "Pinned questions are kept but not re-asked.",
                        implemented: true)
        case .customEntityTypes:
            return Spec(planID: "N-12", group: "Search & organise", title: String(localized: "module.customEntityTypes.title", defaultValue: "Your own record types", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Define types such as 'Contract: parties, value, start date'. Fields fill from your documents where the value is written, and show where it was found.",
                        whenOff: "Types are kept but not filled.",
                        implemented: true, defaultEnabled: true)
        case .riskScore:
            return Spec(planID: "N-13", group: "Investigation", title: String(localized: "module.riskScore.title", defaultValue: "Review priority (documents)", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "In Review coding, documents can be ordered for review by the signals on each one — contradictions citing it, possible gaps found on it, watchlist names it mentions, added this week — each signal listed. It orders reading only; it never scores or ranks people and says nothing about anyone's conduct.",
                        whenOff: "Documents are listed in the order they were added.",
                        implemented: true, defaultEnabled: true, dependsOn: [.reviewCoding])

        // ── Wave 4 ───────────────────────────────────────────────────────
        case .ocrUpgrade:
            return Spec(planID: "W4-1", group: "Reading files", title: String(localized: "module.ocrUpgrade.title", defaultValue: "Improved text recognition", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Reads scanned PDF pages at 300 dpi instead of 144, re-reads earlier scans once on request (keeping the earlier reading if the new one is worse), shows scans whose recognised text is thin, and saves searchable PDF copies.",
                        whenOff: "The current text recognition.",
                        implemented: true, defaultEnabled: true)
        case .extraParsers:
            return Spec(planID: "W4-2", group: "Reading files", title: String(localized: "module.extraParsers.title", defaultValue: "More file types", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Reads Messages history, Safari and Chrome history, PowerPoint 97–2003 (.ppt) slide by slide, and the text of Keynote, Pages and Numbers files (partial). Takes effect the next time the app starts.",
                        whenOff: "These files are kept but not read.",
                        implemented: true)
        case .mailRecovery:
            return Spec(planID: "W4-3", group: "Email evidence", title: String(localized: "module.mailRecovery.title", defaultValue: "Deleted email recovery", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Finds deleted mail that is still present: files in Deleted Items / Trash / Bin folders and messages whose headers mark them deleted or trashed. Shown as recovered and partial, never mixed with live mail. Carving unlisted messages out of Outlook/Notes free space is not included.",
                        whenOff: "Only live mail is read.",
                        implemented: true, defaultEnabled: true)
        case .teamReview:
            return Spec(planID: "W4-4", group: "Sharing", title: String(localized: "module.teamReview.title", defaultValue: "Team review over a shared folder", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Reviewers work on one case through a shared folder with signed logs; tampering is reported at the exact entry. No server.",
                        whenOff: "Single-user cases.",
                        implemented: true, preview: true)

        // ── Wave O ───────────────────────────────────────────────────────
        case .onlineAnswers:
            return Spec(planID: "O-4", group: "Online (your own key)", title: String(localized: "module.onlineAnswers.title", defaultValue: "Answers with your own cloud AI key", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules and the Tools menu: the name of a feature."),
                        detail: "Use an AI plan, or Claude with your own Anthropic key. No case document is sent until you allow AI for that case (questions inside an allowed case go without a further prompt), every send is logged, and answers pass the same evidence check as private ones.",
                        whenOff: "All answers are made on your Mac.",
                        implemented: true, requiresOnline: true)
        }
    }

    // Convenience accessors used by the UI and the flags.
    public var title: String { spec.title }
    /// In the device's words (iPhone and iPad: PlatformWording.device).
    public var detail: String { PlatformWording.device(spec.detail) }

    /// Shown in Settings ▸ Modules on this device: on iPhone and iPad the features that exist only on the Mac (the
    /// menu-bar panel, the Mac's Spotlight index, Import from iPhone or iPad, moving the ledger to an external disk,
    /// DEVONthink, AppleScript and the command line) are left out, and on iPhone the ⌘K palette (no keyboard).
    @MainActor public var offeredOnThisDevice: Bool {
        #if os(macOS)
        true
        #else
        if self == .commandPalette { return !PlatformDevice.isPhone }
        return ![.menuBarAsk, .spotlightIndex, .captureExtensions, .ledgerRelocation, .devonthinkImport, .sendToDevonthink,
                 .shortcutsActions].contains(self)
        #endif
    }
    public var group: String { spec.group }
    public var planID: String { spec.planID }
    public var implemented: Bool { spec.implemented }

    fileprivate var storageKey: String { "kalsmritikosh.product.\(rawValue)" }
}

// MARK: - Scope (owner decision 2026-11-06, docs/IME_Core_and_Add_On_Scope_2026-11-06.md §6)
//
// Four concerns are kept apart, each with its own authority:
//   * core capability   — `disposition` / `coreRetained` below (what the base workflow always has);
//   * optional visibility — the module switch (`ProductModuleFlags`);
//   * purchase entitlement — `entitlement` (no switch grants or revokes a purchase; PurchaseGate decides);
//   * diagnostic / preview — `spec.preview` and the INTERNAL disposition.
// A preset or pack only ever switches modules ON (ModulePreset), and the core safeguards listed in
// `ModuleInvariant` are not switches at all, so no persona or pack can turn one off.

nonisolated public enum ModuleDisposition: String, CaseIterable, Sendable {
    /// Available in the base workflow.
    case core = "CORE"
    /// The capability lives inside a core surface.
    case merge = "MERGE"
    /// The essential part is core (`coreRetained`); the specialist part is the switch.
    case split = "SPLIT"
    /// Revealed on demand.
    case optional = "OPTIONAL"
    /// Diagnostic, not a product promise.
    case `internal` = "INTERNAL"
    /// Removed from the product surface; saved work is preserved.
    case retire = "RETIRE"
    /// Not a v1 offering.
    case deferred = "DEFER"

    /// Shown in the beginner path / main catalog.
    public var isProductSurface: Bool { self != .internal && self != .retire && self != .deferred }
}

/// The §4 families the capability catalog (Settings ▸ Modules) groups optional tools into.
nonisolated public enum CapabilityFamily: String, CaseIterable, Sendable {
    case core, professional, analysis, media, connections, ai, presentation, diagnostics, retired, notInThisVersion

    public var title: String {
        switch self {
        case .core: return String(localized: "module.family.core.title", defaultValue: "Core investigation workflow", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules: the name of a group of features.")
        case .professional: return String(localized: "module.family.professional.title", defaultValue: "Professional workflows", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules: the name of a group of features.")
        case .analysis: return String(localized: "module.family.analysis.title", defaultValue: "Advanced analysis", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules: the name of a group of features.")
        case .media: return String(localized: "module.family.media.title", defaultValue: "Media and geography", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules: the name of a group of features.")
        case .connections: return String(localized: "module.family.connections.title", defaultValue: "Connections and automation", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules: the name of a group of features.")
        case .ai: return String(localized: "module.family.ai.title", defaultValue: "AI assistance", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules: the name of a group of features.")
        case .presentation: return String(localized: "module.family.presentation.title", defaultValue: "Presentation and history exploration", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules: the name of a group of features.")
        case .diagnostics: return String(localized: "module.family.diagnostics.title", defaultValue: "Diagnostics", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules: the name of a group of features.")
        case .retired: return String(localized: "module.family.retired.title", defaultValue: "Retired — kept for earlier work", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules: the name of a group of features.")
        case .notInThisVersion: return String(localized: "module.family.notInThisVersion.title", defaultValue: "Not in this version", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules: the name of a group of features.")
        }
    }

    /// The investigative task the family supports (the catalog's explanation).
    public var task: String {
        switch self {
        case .core: return String(localized: "module.family.core.task", defaultValue: "Collect records, find exact evidence, review it, track what is unresolved and export a source-backed report. Always available; these switches only change how much detail is shown.", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules: what a group of features is for.")
        case .professional: return String(localized: "module.family.professional.task", defaultValue: "When the matter needs a formal legal work product: Bates-numbered productions, bulk review coding, signed read-only case slices and portable proof packages.", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules: what a group of features is for.")
        case .analysis: return String(localized: "module.family.analysis.task", defaultValue: "When the evidence is large or contested: compare a person's accounts over time, screen a list of names, see who wrote to whom, define your own record types, and order documents for review.", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules: what a group of features is for.")
        case .media: return String(localized: "module.family.media.task", defaultValue: "When photos, places or unusual file types matter: similar images, a places list, and browser, Messages and older presentation formats.", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules: what a group of features is for.")
        case .connections: return String(localized: "module.family.connections.task", defaultValue: "When you work with other apps or several Macs: DEVONthink, notes apps, Shortcuts, the menu bar, Spotlight, rules, watched questions and folder sync. DEVONthink, Spotlight, watched questions and folder sync stay off until you turn them on; the rest are on.", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules: what a group of features is for.")
        case .ai: return String(localized: "module.family.ai.task", defaultValue: "When you want an AI to help read: an AI plan or your own Anthropic key, with per-case consent, masking and spending limits. The manual workflow never depends on it.", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules: what a group of features is for.")
        case .presentation: return String(localized: "module.family.presentation.task", defaultValue: "When you want to look at the record another way: filter answers by document date, and rich notes with PDF marks.", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules: what a group of features is for.")
        case .diagnostics: return String(localized: "module.family.diagnostics.task", defaultValue: "For troubleshooting only; not a measure of how well the app works for your case.", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules: what a group of features is for.")
        case .retired: return String(localized: "module.family.retired.task", defaultValue: "No longer part of the investigation product. Turn one on only to reach work you made with it earlier; nothing you saved was deleted.", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules: what a group of features is for.")
        case .notInThisVersion: return String(localized: "module.family.notInThisVersion.task", defaultValue: "Planned for a later version; not available in this one.", table: "Shell", bundle: L10n.bundle, comment: "Settings ▸ Modules: what a group of features is for.")
        }
    }
}

/// How far a module has actually been verified (docs/IME_Core_and_Add_On_Scope_2026-11-06.md §9.9:
/// recommended, built, integration-tested and signed-app-verified are different states).
nonisolated public enum ModuleVerification: String, CaseIterable, Sendable {
    /// Code has landed; no dedicated automated test found.
    case built
    /// Its engine has unit tests in KalsmritikoshTests (evidence: `verificationEvidence`).
    case unitTested = "unit-tested"
    /// Exercised end to end through AppState in the test host.
    case integrationTested = "integration-tested"
    /// Verified by a person in a signed build. No module claims this from the agent side.
    case signedAppVerified = "signed-app-verified"
}

/// Whether a module is something bought. No module switch is a purchase: subscriptions are decided by
/// PurchaseGate (creating/editing/analysing), and AI credits by the AI plan.
nonisolated public enum ModuleEntitlement: String, Sendable {
    case none
    /// Uses an AI plan's credits or the person's own Anthropic key; the switch itself sells nothing.
    case aiPlanOrOwnKey = "ai-plan-or-own-key"
}

extension ProductModule {

    /// §6 — the scope decision for every module. The single authority for disposition.
    public var disposition: ModuleDisposition {
        switch self {
        case .advancedSearchSyntax, .searchCoverageBadge, .signedReceipts, .userTags, .deepLinks,
             .commandPalette, .importQueue, .leastDataOnline, .answerPath, .annotations, .specPSTReader,
             .appLock, .byteRangeItems, .onlinePIIMasking, .ocrUpgrade, .writtenNotes:
            return .core
        case .gapMap, .corroborationMeter, .devilsAdvocate, .liveFactCheck, .livingDossiers, .timelineGraph,
             .issueChronology, .userGroups:
            return .merge
        case .proofBundles, .timeTravel, .caseSlices, .emailAuthenticity, .nearDuplicates, .legalProduction,
             .exportFormats, .smartCollections, .captureExtensions, .reviewCoding, .riskScore, .extraParsers,
             .richDocuments:
            return .split
        case .shortcutsActions, .ledgerRelocation, .statementDrift, .devonthinkImport, .sendToDevonthink,
             .proactiveAlerts, .communicationAnalysis, .watchlists, .menuBarAsk, .imageIntelligence, .locationMap,
             .notesImport, .questionMonitors, .customEntityTypes, .mailRecovery, .onlineAnswers, .filingSuggestions,
             .folderSync, .spotlightIndex:
            return .optional
        case .archiveSelfScore:
            return .internal
        case .studioOutputs, .contentCreatorPersona:
            return .retire
        case .teamReview:
            return .deferred
        }
    }

    /// The catalog family (§4).
    public var family: CapabilityFamily {
        switch disposition {
        case .internal: return .diagnostics
        case .retire: return .retired
        case .deferred: return .notInThisVersion
        case .core, .merge:
            return [.leastDataOnline, .onlinePIIMasking].contains(self) ? .ai : .core
        case .split, .optional:
            switch self {
            case .legalProduction, .reviewCoding, .caseSlices, .proofBundles, .exportFormats:
                return .professional
            case .statementDrift, .communicationAnalysis, .watchlists, .customEntityTypes, .riskScore,
                 .nearDuplicates, .emailAuthenticity, .mailRecovery:
                return .analysis
            case .imageIntelligence, .locationMap, .extraParsers:
                return .media
            case .onlineAnswers:
                return .ai
            case .timeTravel, .richDocuments:
                return .presentation
            default:
                return .connections
            }
        }
    }

    /// For SPLIT (and MERGE) modules: what stays available in the core with the switch OFF. Each
    /// statement is backed by code that does not read this module's switch (tested in ScopeCoreTests).
    public var coreRetained: String? {
        switch self {
        case .legalProduction: return "Legal holds: create, release, and block forgetting and erasing (Tools ▸ Legal holds)."
        case .exportFormats: return "Case reports in PDF, Word and CSV, and timeline/entity/source tables as CSV, Word or PDF."
        case .smartCollections: return "Saved searches (Tools ▸ Documents ▸ Saved searches)."
        case .reviewCoding: return "Privileged documents are withheld from every export; manual review states in the case."
        case .extraParsers: return "Common Office, PDF, email, image (OCR) and archive formats."
        case .captureExtensions: return "“Save to Investigations Made Easy” in the Share and Services menus, unless switched off by you."
        case .caseSlices: return "Redacted case reports through the one export route."
        case .proofBundles: return "Export receipts and the re-check of every citation on export."
        case .nearDuplicates: return "Exact duplicates are recognised; stored version groups still count once in source counts."
        case .emailAuthenticity: return "Email headers and provenance are kept with every message."
        case .timeTravel: return "Dates and date filters in search (before:, after:)."
        case .richDocuments: return "Markdown notes with versions, and highlights on any passage."
        case .riskScore: return "Contradictions, gaps and watchlist matches stay visible where they are found."
        case .corroborationMeter: return "Citations, and copies counted once, are always kept."
        case .timelineGraph: return "Chronology and people lists in the case file."
        case .livingDossiers: return "People and organisations in the case."
        case .gapMap: return "Unanswered questions and the gap list in the case."
        case .issueChronology: return "The ordinary chronology."
        case .userGroups: return "Case scope and tags organise case evidence."
        case .devilsAdvocate: return "Contradictions found during the normal search are always shown."
        case .liveFactCheck: return "Citations are re-checked on every report export."
        default: return nil
        }
    }

    public var entitlement: ModuleEntitlement { self == .onlineAnswers ? .aiPlanOrOwnKey : .none }

    /// Search tokens that prove a `unitTested` claim: each must occur in a KalsmritikoshTests source
    /// (ScopeInventoryDriftTests checks this, so the level can never be claimed without the test).
    public var verificationEvidence: [String] {
        switch self {
        case .advancedSearchSyntax: return ["AdvancedSearchCompiler"]
        case .userTags: return ["TagsRepository"]
        case .commandPalette: return ["PaletteCatalog"]
        case .gapMap: return ["GapDetector"]
        case .corroborationMeter: return ["CorroborationMeter", "SourceIndependenceGrouper"]
        case .riskScore: return ["ReviewPriority"]
        case .onlinePIIMasking: return ["PIIMasker"]
        case .userGroups: return ["X-2 Your own folders"]
        case .filingSuggestions: return ["X-1 See Also"]
        case .richDocuments: return ["X-3 Rich text notes"]
        case .folderSync: return ["X-5 Sync"]
        case .writtenNotes: return ["P-2 Your own notes"]
        case .annotations: return ["W2-1 highlights"]
        case .nearDuplicates: return ["NearDuplicateFinder"]
        case .legalProduction: return ["ProductionBuilder"]
        case .exportFormats: return ["LedgerExportRenderer"]
        case .appLock: return ["AppLock"]
        case .byteRangeItems: return ["W2-8 very large items"]
        case .devonthinkImport: return ["DevonthinkPackage"]
        case .captureExtensions: return ["ShareInbox"]
        case .imageIntelligence: return ["N-7 image grouping"]
        case .notesImport: return ["N-9 notes formats"]
        case .extraParsers: return ["W4-2 Keynote"]
        case .teamReview: return ["W4-4 team review"]
        case .shortcutsActions: return ["P-4 AppleScript dictionary"]
        case .reviewCoding: return ["ReviewCodesRepository"]
        default: return []
        }
    }

    /// Honest verification level: unit-tested only where test evidence exists; nothing is claimed as
    /// integration-tested or signed-app-verified here.
    public var verification: ModuleVerification {
        guard spec.implemented else { return .built }
        return verificationEvidence.isEmpty ? .built : .unitTested
    }

    /// Privacy-sensitive connections: never switched on by a preset, a pack or a migration — only by
    /// the person (docs/IME_Core_and_Add_On_Scope_2026-11-06.md §9.2 / §9.5).
    public static let neverSwitchedOnAutomatically: Set<ProductModule> = [
        .onlineAnswers, .spotlightIndex, .folderSync, .questionMonitors
    ]

    /// Owner instruction 2026-11-15 ("All preview should be active … no surprise"): every built module defaults
    /// ON except these, each with the reason it stays off (`why`, shown in Settings) and the decision it rests on.
    /// Nothing else may default off (FeatureSwitchDefaultsTests); docs/FEATURE_SWITCHES.md is generated from this.
    public struct OffByDefault: Sendable {
        public let why: String
        public let decision: String
    }

    public static let offByDefault: [ProductModule: OffByDefault] = [
        .onlineAnswers: OffByDefault(
            why: "It sends case material to an AI over the internet, so it waits for you: Private mode, with no connection, is the default.",
            decision: "SHIP_DECISIONS 2026-10-15 (O-1, Online opt-in) and 2026-10-24 (AI off by default); privacy policy; scope 2026-11-06 §9.2."),
        .leastDataOnline: OffByDefault(
            why: "Part of Online mode: it sets how much may be sent to the AI each day, which you choose when you turn Online on.",
            decision: "Online is opt-in (SHIP_DECISIONS 2026-10-15); it changes what the AI receives, and the 2026-11-06 scaffolding-only mandate allows no AI-answer change."),
        .onlinePIIMasking: OffByDefault(
            why: "Part of Online mode: masking is your choice when you turn Online on, as the privacy policy says, and it changes what the AI reads.",
            decision: "Privacy policy (\u{201C}if you turned masking on\u{201D}); Online is opt-in (SHIP_DECISIONS 2026-10-15); scaffolding-only mandate 2026-11-06."),
        .spotlightIndex: OffByDefault(
            why: "It copies document titles and summaries into macOS's own search index, outside the app.",
            decision: "Owner decision 2026-11-06 (scope §9.2/§9.5): only the person switches it on; never a preset, pack or migration."),
        .folderSync: OffByDefault(
            why: "It writes your notes and files into a folder that another service moves, under a passphrase you set.",
            decision: "Owner decision 2026-11-06 (scope §9.2/§9.5): only the person switches it on; never a preset, pack or migration."),
        .questionMonitors: OffByDefault(
            why: "It re-asks pinned questions after every import without being asked, and in Online mode that can spend AI credits.",
            decision: "Owner decision 2026-11-06 (scope §9.2, no automated monitoring switched on for the person)."),
        .devonthinkImport: OffByDefault(
            why: "Only for people who also use DEVONthink.",
            decision: "Owner decision 2026-11-06 (scope): off for new installs; an earlier install keeps its own setting."),
        .sendToDevonthink: OffByDefault(
            why: "Only for people who also use DEVONthink.",
            decision: "Owner decision 2026-11-06 (scope): off for new installs; an earlier install keeps its own setting."),
        .appLock: OffByDefault(
            why: "Switched on, it locks the app every time it opens and asks for Touch ID or your Mac password. The ledger is encrypted on disk either way.",
            decision: "Agent decision 2026-11-15 under the owner's no-surprise instruction, for owner review: an uninvited lock at every launch (including App Review's first launch) is the surprise the instruction forbids."),
        .archiveSelfScore: OffByDefault(
            why: "A troubleshooting check, not a feature of your case work.",
            decision: "Owner decision 2026-11-06 (scope): the archive accuracy score became a diagnostic under Settings ▸ Advanced. Switched off as a decider by AI-43 (owner 2026-11-23, AI does the thinking): it cannot be switched on unless RetiredPaths.retiredProductModules is."),
        .studioOutputs: OffByDefault(
            why: "Retired; kept only so work you made with it earlier stays reachable.",
            decision: "Owner decision 2026-11-06 (scope): retired from the investigation product. Switched off as a decider by AI-43 (owner 2026-11-23, AI does the thinking): it cannot be switched on unless RetiredPaths.retiredProductModules is."),
        .contentCreatorPersona: OffByDefault(
            why: "Retired; kept only so saved publish packages stay readable.",
            decision: "Owner decisions 2026-10-23 and 2026-11-06: retired from the investigation product. Switched off as a decider by AI-43 (owner 2026-11-23, AI does the thinking): it cannot be switched on unless RetiredPaths.retiredProductModules is."),
        .extraParsers: OffByDefault(
            why: "It reads Messages and browser history databases and older PowerPoint and Keynote files, which the app's measured format list does not yet cover; turn it on when you add such files yourself.",
            decision: "SHIP_DECISIONS §1 launch claim (never claim a format that has not passed the declared matrix: CAPABILITY_MATRIX.md has no fixture for Messages, Safari or Chrome history, and Keynote is partial) and App Review (other apps' data only when the person authorises it), as for the older iMessage and browser loaders."),
        .teamReview: OffByDefault(
            why: "Not available in this version.",
            decision: "D-TEAM (SHIP_DECISIONS 2026-11-13): 1.0 is solo; team cases are planned for 1.1. Not listed in Settings.")
    ]
}

/// Guarantees that exist so the switches stay safe. They are listed in the
/// matrix so nobody mistakes them for missing switches.
nonisolated public enum ModuleInvariant: String, CaseIterable, Sendable {
    case sendPreview, outboundLog, evidenceGate, noSilentModeFallback, privateIsDefault, mainAppHasNoNetwork
    // Core safeguards (owner decision 2026-11-06): no module, persona or pack switches these off.
    case legalHoldsBlockErasure, exportRechecks, erasureAlwaysAvailable, coverageRecorded, perCaseAIConsent, presetsOnlySwitchOn

    public var statement: String {
        switch self {
        case .legalHoldsBlockErasure: return "Legal holds can be created and released with every module off, and a hold always blocks forgetting and erasing."
        case .exportRechecks:       return "Every case export re-checks its citations, privilege and access, whatever is switched on."
        case .erasureAlwaysAvailable: return "Backup, restore and erasure (Settings ▸ Your data) are never behind a module or a purchase."
        case .coverageRecorded:     return "What each search and case could and could not read is always recorded; a switch only changes how much is shown."
        case .perCaseAIConsent:     return "No case document goes to an AI without that case's permission, whatever module is on."
        case .presetsOnlySwitchOn:  return "A persona preset or pack only switches modules on — never a safeguard off — and never switches on Online, Spotlight, sync or watched questions."
        case .sendPreview:          return "Nothing goes online without the user seeing what will be sent (O-5)."
        case .outboundLog:          return "Every online send is recorded with a receipt (O-5)."
        case .evidenceGate:         return "Online answers pass the same claim–evidence check as private ones; cloud text is never primary evidence (O-6)."
        case .noSilentModeFallback: return "If Online fails the app says so and offers a private answer; it never switches mode on its own (O-7)."
        case .privateIsDefault:     return "A new user starts in Private mode (owner decision 2026-10-15)."
        case .mainAppHasNoNetwork:  return "The main app keeps no network permission; only the network helper has it (O-2, W0-C)."
        }
    }
}

/// Thread-safe, nonisolated accessor over UserDefaults (FeatureFlags convention).
nonisolated public enum ProductModuleFlags {

    /// Modules built but outside the locked v1 contract (single user, no team features).
    public nonisolated static let outOfV1Scope: Set<ProductModule> = [.teamReview]

    /// Owner 2026-12-18: "switch off the DEVONthink for now" — Import a DEVONthink database and Send to DEVONthink are
    /// not offered in this release (whatever was stored; the stored choice is kept for a later release).
    public nonisolated static let switchedOffThisRelease: Set<ProductModule> = [.devonthinkImport, .sendToDevonthink]

    /// AI-43 (owner 2026-11-23, AI does the thinking): rule-made scoring and outputs switched off as deciders — never
    /// run, whatever was stored, unless RetiredPaths.retiredProductModules is switched back on. Saved work stays.
    public nonisolated static let switchedOffByAISplit: Set<ProductModule> = [.archiveSelfScore, .studioOutputs, .contentCreatorPersona]

    public nonisolated static func isEnabled(_ m: ProductModule) -> Bool {
        disabledReason(m) == nil && storedOrDefault(m)
    }

    /// Why the module cannot run now, or nil when it is freely switchable. The
    /// stored choice is never erased by a gate.
    public nonisolated static func disabledReason(_ m: ProductModule) -> String? {
        let s = m.spec
        guard s.implemented else { return "Coming in a later build (\(s.planID))" }
        // F6 listing audit — the v1 contract is single-user (SHIP_DECISIONS §0): team features are
        // not offered in this version, even as a preview.
        if outOfV1Scope.contains(m) { return "Not part of this version (single-user)" }
        if switchedOffThisRelease.contains(m) { return "Not part of this version" }
        if switchedOffByAISplit.contains(m), !RetiredPaths.isOn(.retiredProductModules) {
            return "Switched off — the AI does this thinking now (owner decision 2026-11-23)"
        }
        if s.preview, !showPreviewFeatures { return "Preview — not yet verified; turn on “Show preview features” to try it" }
        if s.requiresOnline {
            if !ConnectivityMode.onlineAvailableInThisBuild { return "Online mode is not available in this build" }
            if ConnectivityMode.current != .online { return "Needs Online mode" }
        }
        if s.requiresAI, !FeatureFlags.aiRegimeValue().allowsAI {
            return EvidenceOnlyRelease.enforced ? "Not in this version — answers are evidence-only (no AI model)" : "Needs AI — choose “AI · evidence-gated” or “AI · free”"
        }
        for dep in s.dependsOn where !isEnabled(dep) {
            return "Requires “\(dep.title)”"
        }
        return nil
    }

    static let showPreviewKey = "kalsmritikosh.product.showPreview"

    /// Preview features (built, not yet verified on real data/hardware) are hidden unless this is on.
    public nonisolated static var showPreviewFeatures: Bool {
        get { AppDefaults.store.bool(forKey: showPreviewKey) }
        set { AppDefaults.store.set(newValue, forKey: showPreviewKey) }
    }

    public nonisolated static func setEnabled(_ m: ProductModule, _ on: Bool) {
        AppDefaults.store.set(on, forKey: m.storageKey)
        if m == .captureExtensions { ShareInbox.mirrorSwitch() }   // the Share extension reads the copy
    }

    #if DEBUG
    /// Per-task module switches for tests (Debug builds only), the same pattern as `PaidUse.TestOverride`.
    /// The preference store is one per test host, and suites run in parallel: a suite that wrote its
    /// switches there and put them back afterwards undid another suite's switches while that suite was
    /// still running (found 2026-11-12: the base-case journey saw the import queue come back on, and the
    /// lapsed-boundary suite saw a pack it had switched off come back on). A test sets these for its own
    /// task tree instead; nothing global changes.
    public enum TestOverride {
        @TaskLocal public static var modules: [ProductModule: Bool]?
    }
    #endif

    private nonisolated static func storedOrDefault(_ m: ProductModule) -> Bool {
        #if DEBUG
        if let o = TestOverride.modules?[m] { return o }
        #endif
        let d = AppDefaults.store
        if d.object(forKey: m.storageKey) == nil { return m.spec.defaultEnabled }
        return d.bool(forKey: m.storageKey)
    }

    /// The person's own stored choice for a module, or nil when they never set it.
    public nonisolated static func explicitChoice(_ m: ProductModule, store: UserDefaults = AppDefaults.store) -> Bool? {
        #if DEBUG
        if store === AppDefaults.store, let o = TestOverride.modules?[m] { return o }   // a test's own switches
        #endif
        return store.object(forKey: m.storageKey) == nil ? nil : store.bool(forKey: m.storageKey)
    }

    /// SPLIT captureExtensions — the core part: "Save to Investigations Made Easy" in the Share and
    /// Services menus works unless the person switched “Import from iPhone or iPad” off themselves
    /// (an explicit choice made when the switch still covered the Share menu is kept).
    public nonisolated static var shareMenuCaptureAvailable: Bool {
        explicitChoice(.captureExtensions) ?? true
    }

    /// The storage key of a module (for migrations and tests).
    public nonisolated static func storageKey(_ m: ProductModule) -> String { m.storageKey }
}

/// Scope migration (owner decision 2026-11-06). New installs get the new defaults; an install that
/// existed before keeps exactly what it had: for every module whose default changed, the OLD default is
/// written as its stored value when the person never chose one. It never switches on anything listed in
/// `ProductModule.neverSwitchedOnAutomatically`, and explicit choices are never touched.
nonisolated public enum ModuleScopeMigration {
    static let revisionKey = "kalsmritikosh.product.scopeRevision"
    static let revision = 2

    /// Modules whose `defaultEnabled` changed on 2026-11-06, with the default they had before.
    public static let previousDefaults: [ProductModule: Bool] = [
        .devonthinkImport: true, .sendToDevonthink: true,
        .searchCoverageBadge: false, .writtenNotes: false
    ]

    /// Revision 2 (owner instruction 2026-11-15, every built feature on): revision 1 stored OFF for these on an
    /// earlier install — the old default, not a choice the person made — and the store cannot tell that value
    /// from one the person set. They follow the new default (ON); What's new in Help says so.
    public static let revisionOnePinnedOff: [ProductModule] = [.searchCoverageBadge, .writtenNotes]

    /// True when this preference store belongs to an install that ran before (onboarding seen, a role
    /// chosen, or any module switch stored).
    public static func isPriorInstall(_ store: UserDefaults) -> Bool {
        if store.object(forKey: "kalsmritikosh.onboarding.shown") != nil { return true }
        if store.object(forKey: ModulePreset.personaKey) != nil { return true }
        return ProductModule.allCases.contains { store.object(forKey: ProductModuleFlags.storageKey($0)) != nil }
    }

    /// Run once at launch, before anything reads a module switch. Returns the modules it pinned.
    @discardableResult
    public static func run(_ store: UserDefaults = AppDefaults.store) -> [ProductModule] {
        let ranRevision = store.integer(forKey: revisionKey)
        guard ranRevision < revision else { return [] }
        var pinned: [ProductModule] = []
        if ranRevision == 1 {
            // Already pinned by revision 1: release the two OFF pins so they follow the new ON default. Nothing
            // else is touched; every other stored value is the person's own choice and stays.
            for m in revisionOnePinnedOff where store.object(forKey: ProductModuleFlags.storageKey(m)) as? Bool == false {
                store.removeObject(forKey: ProductModuleFlags.storageKey(m))
            }
            store.set(revision, forKey: revisionKey)
            return []
        }
        if isPriorInstall(store) {
            for (m, old) in previousDefaults.sorted(by: { $0.key.rawValue < $1.key.rawValue })
            where store.object(forKey: ProductModuleFlags.storageKey(m)) == nil {
                // Never switch on a privacy-sensitive connection, even to restore an old default.
                if old && ProductModule.neverSwitchedOnAutomatically.contains(m) { continue }
                // Revision 2: an old OFF default is not kept any more — the module follows the new ON default.
                if !old && revisionOnePinnedOff.contains(m) { continue }
                store.set(old, forKey: ProductModuleFlags.storageKey(m))
                pinned.append(m)
            }
        }
        store.set(revision, forKey: revisionKey)
        return pinned
    }
}

/// Role presets: choosing a role in onboarding or on Home switches ON the modules
/// that role needs. A preset only turns modules on — it never turns off anything
/// the person chose — and never includes preview modules or modules whose feature
/// DEVONthink already has (those stay off until the person turns them on).
nonisolated public enum ModulePreset {
    /// Core review aids every role gets (2026-11-06: connectors and near-duplicate grouping left this
    /// list — they are optional; DEVONthink users get theirs from the "devonthink" role).
    public static let everyone: [ProductModule] = [
        .searchCoverageBadge, .signedReceipts, .corroborationMeter, .devilsAdvocate,
        .answerPath, .gapMap
    ]

    public static func modules(forPersona id: String) -> [ProductModule] {
        let extra: [ProductModule]
        switch id {
        case "legal":
            extra = [.reviewCoding, .issueChronology, .legalProduction, .caseSlices, .proofBundles, .gapMap, .exportFormats]
        case "investigation":
            // Owner decision 2026-11-06 (scope): the investigator starts with the core workflow only —
            // specialist tools (email forensics, recovery, communication graph, watchlists, alerts,
            // similar images) are in the capability catalog, switched on when needed.
            extra = [.timelineGraph, .livingDossiers, .deepLinks, .importQueue, .writtenNotes] + investigatorBasics
        case "journalism":
            extra = [.liveFactCheck, .statementDrift, .gapMap, .proofBundles, .watchlists, .proactiveAlerts]
        case "research":
            extra = [.notesImport, .smartCollections, .exportFormats, .timeTravel]
        case "devonthink":
            extra = [.devonthinkImport, .sendToDevonthink, .proofBundles, .timeTravel, .livingDossiers]
        default:
            extra = []
        }
        // The investigation role is the main app (owner decision 2026-11-03): its own tools are switched
        // on even where DEVONthink has a similar feature. Other roles keep the companion rule.
        let companionExempt: Set<ProductModule> = id == "investigation" ? Set(extra) : []
        return (everyone + extra).filter {
            !$0.spec.preview && $0.spec.implemented && (!$0.alsoInDevonthink || companionExempt.contains($0))
                && $0.disposition.isProductSurface && !ProductModule.neverSwitchedOnAutomatically.contains($0)
        }
    }

    /// Owner decision 2026-11-03: investigators get search syntax, tags and highlights by default — the
    /// basics competing investigation tools (Datashare, Magnet Review, Casefleet) treat as standard.
    public static let investigatorBasics: [ProductModule] = [.advancedSearchSyntax, .userTags, .annotations]

    /// Switch on the persona's modules (never switches anything off).
    public static func apply(persona id: String) {
        for m in modules(forPersona: id) { ProductModuleFlags.setEnabled(m, true) }
    }

    static let personaKey = "kalsmritikosh.persona"
    static let investigationPresetRevisionKey = "kalsmritikosh.preset.investigation.revision"
    /// Raised when the investigation role gains tools (2026-11-03: its listed relationship/timeline views were
    /// never switched on, and search syntax, tags and highlights joined it).
    static let investigationPresetRevision = 2

    /// Someone who chose the investigation role before its tools changed gets them once, at launch — the same
    /// switch-on-only preset as choosing the role again. Anything they turn off afterwards stays off.
    @discardableResult
    public static func refreshInvestigationRole(_ store: UserDefaults = AppDefaults.store) -> Bool {
        guard store.string(forKey: personaKey) == "investigation",
              store.integer(forKey: investigationPresetRevisionKey) < investigationPresetRevision else { return false }
        apply(persona: "investigation")
        store.set(investigationPresetRevision, forKey: investigationPresetRevisionKey)
        return true
    }

    /// For someone using Kalsmritikosh on its own, without DEVONthink: the features DEVONthink
    /// also has (tags, highlights, smart collections, capture, Spotlight and the rest), which the
    /// companion positioning otherwise leaves off. Built, non-preview modules only.
    /// Privacy-sensitive connections (Spotlight, folder sync) are never part of it: they copy text out of
    /// the app, so they stay an explicit choice of their own (2026-11-06).
    public static var standalone: [ProductModule] {
        ProductModule.allCases.filter { $0.alsoInDevonthink && $0.spec.implemented && !$0.spec.preview
            && !ProductModule.neverSwitchedOnAutomatically.contains($0) }
            .sorted { $0.rawValue < $1.rawValue }
    }

    /// Switch on the standalone set (never switches anything off).
    public static func applyStandalone() {
        for m in standalone { ProductModuleFlags.setEnabled(m, true) }
    }
}

