# Investigations Made Easy — the complete user guide

This guide is for anyone who uses Investigations Made Easy on a Mac (and its iPhone and iPad companion). You do not need any technical knowledge. It tells you what is in the app, what each screen and button does, and what to do in any situation.

How to use this guide:

- If you are new, read sections 1 and 2, then follow "Start a case" in section 4.
- If something looks wrong, go straight to section 5, "What to do if…".
- If you meet a word you do not know, look in section 7, the glossary.
- Words in quotation marks, such as “Add documents…”, are the exact words you see on the screen.
- The arrow ▸ means "then choose". For example, Settings ▸ Your data means "open Settings, then the Your data part".

The app's own Help (⌘?) holds the same information, works offline and can be searched.

In this release the app is shown in **English only**, on the Mac, the iPhone and the iPad. Your documents can be in any language: they are still kept, searched and read.

---

## 1. What the app is, and what it is not

### What it is

Investigations Made Easy reads the documents and e-mail you already have, on your own Mac. From them it builds a record: the people and organisations, the dated events, a timeline, the money, and the exact passage each fact came from.

You start a case, bring documents into it, ask questions, check what the app found, decide what you keep, and export a report. Every statement in that report points to its source. Where the documents do not answer a question, the app says so instead of guessing.

The main ideas:

- **Private, on this Mac.** Your documents, your library and your cases stay on your Mac. The library is encrypted. There is no account, no sign-in, no tracking and no analytics.
- **Evidence first.** Every answer and every fact carries its source. A quote is checked word for word against the document before you see it. Conflicting documents are shown side by side, never averaged.
- **You decide.** The app finds, organises and documents. It does not decide guilt, liability or any outcome. Nothing becomes a finding until a person accepts it.
- **AI is optional and needs your permission.** Without AI, nothing leaves your Mac. If you turn AI on (with an AI plan or your own Anthropic key), the app asks your permission once per case before that case's documents are sent. You can stop it at any time.

### What it is not

- It is **not** a chat-with-your-files tool that makes things up. If no passage supports an answer, the answer says so.
- It is **not** legal, accounting, medical or disciplinary advice. Professional judgement stays with you.
- It does **not** replace reading the source. A quote can be real while the document itself is wrong, out of date or one-sided.
- It does **not** move or change your files. Files are read where they are.
- It is **not** a cloud service. There is no sync of your archive to any server of ours. You move it with a backup.
- It is **not** "certain". The confidence it shows is its own grading, not a guarantee.

### Two ways of working

| Way of working | What happens | What leaves your Mac |
|---|---|---|
| Without AI (the default) | The app reads, organises and searches your documents with its own rules. Answers are passages and values your documents state, with sources, or an honest "the documents don't say". It does not read what the documents *mean*. | Nothing. |
| With AI (optional) | Claude, Anthropic's AI, reads the documents of a case you allow and answers. Every statement it makes is checked against its quote before you see it. | Only the documents and questions of the cases you allow, as described in section 6. |

---

## 2. First start

### 2.0 Before you start: the agreement

The first time you open the app, on the Mac and on the iPhone or iPad, it shows **"Before you start"**: six short points
from the Terms of Use and the Privacy Policy.
- The app is a tool, not advice, and every conclusion is yours.
- AI answers can be wrong; in the publisher's own tests about 92–95 % were fully right.
- You are responsible for your files and the personal data in them.
- What is sent to the AI provider, and when.
- A qualified person reviews anything that informs a decision about someone.
- You must be 18 or older, and the app comes "as is".

Read the full texts with **Read the Terms of Use** and **Read the Privacy Policy**. Then tick **"I have read and agree to the
Terms of Use and the Privacy Policy"** and choose **Agree and continue**. The button works only once the box is ticked.
**Quit** closes the app without using it.

The app keeps the version you agreed to and the time on your device; Settings ▸ Legal & Privacy shows them. When the
terms change, the screen comes back as **"The Terms of Use have changed"** and asks you to agree to the new version.

### 2.1 The introduction

The first time you open the app, a short introduction appears. You can close it at any time (the ✕ in the corner, or Esc) and set things up later.

1. **Welcome.** You can press “Try a sample case” to open a practice case with its own separate library and a step-by-step tutorial. Nothing is mixed with your own documents. The app relaunches into the sample. “Back to my archive” in the banner brings you back.
2. **Your work.** Choose your profession (see 2.2) and, if you like, what your cases are usually about. You can also name your first case. This step is optional.
3. **What this Mac can do.** A short summary of your Mac.
4. **Pick your first folder.** Choose a folder of documents. The app reads it in place. You can add more later from Evidence ▸ Sources, or add files straight into a case with “Add documents…”.
5. **You're ready.** “Open the Get started guide” opens the step-by-step guide in Help.

You can replay the introduction any time: Help ▸ Replay the Introduction.

### 2.2 Choosing your profession

Your profession sets the app to the way you work: your own word for a case, your everyday tools first, your usual outputs, and how each new case starts. Answers and evidence are the same for every profession.

Choose it in the introduction, in Settings ▸ Your work, or with “Change” next to “YOUR WORK” at the top of the sidebar. You can change it at any time. Cases already opened keep the profession they were opened under.

| Profession (as shown) | Your word for a case | New case button | Case report name | Case tools menu |
|---|---|---|---|---|
| Investigator | case | “New case…” | Case file report | “Case tools” |
| Lawyer or litigation support | matter | “New matter…” | Matter report | “Matter tools” |
| Journalist or fact-checker | story | “New story…” | Story verification file | “Story tools” |
| Researcher | project | “New project…” | Research report | “Project tools” |
| Insurance investigator (SIU) | claim | “New claim…” | Claim file report | “Claim tools” |
| Forensic accountant | engagement | “New engagement…” | Engagement report | “Engagement tools” |
| Compliance or HR | case | “New case…” | Investigation report | “Case tools” |
| Genealogist | research case | “New research case…” | Proof report | “Research case tools” |
| Someone sorting out their own matter | file | “New file…” | My file | “My file's tools” |

The other buttons follow the same word. For example a lawyer sees “Ask about this matter”, “Search matter evidence” and “Auto-fill this matter”. Someone sorting out their own matter sees “Ask about my file” and “Auto-fill my file”, and the jobs screen is called “Guided steps”. In this guide we use the investigator's words ("case", “Ask about this case” and so on). They do the same thing for everyone.

What each profession hands over at the end (its “Your outputs”):

| Profession | Usual outputs |
|---|---|
| Investigator | Case report, exhibit list, custody report |
| Lawyer | Matter report, exhibit list, privilege log, production set (Bates numbers) |
| Journalist | Story verification file, claim table, fact-check memo |
| Researcher | Research report, research review |
| Insurance investigator (SIU) | Claim file report, SIU referral, exhibit list, custody report |
| Forensic accountant | Engagement report, forensic engagement work, exhibit list |
| Compliance or HR | Investigation report, HR investigation report, exhibit list, case log |
| Genealogist | Proof report, proof argument, exhibit list |
| Your own matter | My file, dispute file |

Also in Settings ▸ Your work:

- **What it is about** — the usual subject of your cases. A new case starts with that subject's plan, tasks with due dates and starter issues. You can pick another in “New case…”.
- **Where you mostly work** — your usual country. It is suggested from this Mac's region setting until you confirm it. It is used for new cases only (for example to choose the paper size of reports and the language scans and recordings are read in first). It is never taken from your location.
- **Pictures on the map** — choose icons or emoji for the case map.

### 2.3 Plans, prices and credits

The app is a free download. To work on your own documents you need a plan. Without a plan you can still open the sample case, read Help and look around.

There are four plans (each monthly or yearly) and two credit packs. All plans include all nine professions and every job.

| Plan | US price (monthly / yearly) | What you get | AI | Free trial |
|---|---|---|---|---|
| **Workbench** | $4.99 / $39.99 | Every profession and job on your Mac: adding documents, the case file, timelines, jobs and exports. | Online AI only with **your own Anthropic key**, billed to you by Anthropic. | 14 days for eligible new subscribers (no AI credits). |
| **AI Included** | $39 / $389.99 | Everything in Workbench, plus **2,000 AI credits a month** (yearly: also 2,000 a month). No AI account or key needed. | Claude through the publisher's service. | None. |
| **AI Pro** | $99 / $989.99 | Everything in Workbench, plus **6,000 credits a month** (yearly plan: 5,400 a month) and larger whole-case reads. | As AI Included. | None. |
| **Highest Precision** | $249 / $2,489.99 | Everything in AI Pro, plus **15,000 credits a month** (yearly plan: 13,500 a month) and the highest checking (see below). | As AI Included. | None. |
| **Credit pack 500** | $9.99, once | 500 credits that never expire. | Pays for AI questions. | — |
| **Credit pack 2,000** | $34.99, once | 2,000 credits that never expire. | Pays for AI questions. | — |

Prices are the US App Store prices. The App Store shows the price for your own country; the app never shows a made-up price.

**Credits.** 1 credit = US$0.01 of AI cost. Each request is charged what it actually cost, in whole credits, at least 1. A failed request costs nothing. Monthly credits renew on the day of your purchase each month (yearly plans too) and do not carry over.

| Limit | AI Included | AI Pro | Highest Precision | Pay as you go |
|---|---|---|---|---|
| Credits per month | 2,000 | 6,000 (yearly: 5,400) | 15,000 (yearly: 13,500) | none (packs only) |
| Most credits for one request | 400 | 400 | 400 | 400 |
| Most credits for one confirmed whole-case read | 600 | 3,000 | 6,000 | 600 |
| Daily limit | 1,500 | 4,000 | 10,000 | 1,500 |

**What things usually cost.** Reading a case for the first time costs about 1–2 credits per 1,000 words of its text. A question within an hour of the last one in that case usually costs 5–30 credits, because the AI re-uses the case it already read. After an idle hour the first question costs about the first-read amount again. The app shows the estimate before it reads a whole case (for example “about 120 credits; you have 840”).

**Highest Precision** adds the highest checking:

- Every answer is read a second time in a separate AI reading (the "Second AI check"). Where the two readings differ, an AI decides from the documents, and that decision is still checked against every quote.
- The second check also includes a **text-only reading**: the documents' own text, without the page readings.
- Every page of every PDF and picture is also read by the AI as an image, so scans, tables and handwriting are read twice.
- These checks use about 2–3 times the credits of an ordinary answer. More checks lower the chance of a mistake. They do not make an answer certain. Check the cited sources before relying on it.

**Credit packs and pay as you go.** You can buy a pack with no subscription ("pay as you go"). Then your AI questions use the pack, once Online AI is set to AI credits. Adding documents, editing and jobs still need Workbench. A pack bought with an AI plan is used after the plan's monthly credits. A pack is yours however you use AI and never expires.

**One subscription, never two.** Moving up (Workbench → AI Included → AI Pro → Highest Precision) starts at once and Apple refunds the unused part. Moving down, or between monthly and yearly, takes effect at the next renewal.

**Renewal and cancelling.** Subscriptions renew automatically unless cancelled at least a day before the period ends. Cancel in your Apple Account: Help ▸ Manage Subscription (Apple Account)…, or “Manage subscription” on the plan screen. Apple handles payment, renewal, refunds and restore. The app never sees your payment details. Subscribing never turns AI on by itself.

**Where AI is not offered.** Online AI is not offered for App Store accounts in mainland China, Hong Kong, Macao, Russia, Belarus, Venezuela, Afghanistan, Myanmar, Yemen, Iran, North Korea, Syria and Cuba. There only Workbench is sold, and your own key cannot be used either. You must be 18 or older to use Online AI.

### 2.4 Turning AI on

You have two choices. Pick one.

**A. With an AI plan (AI Included, AI Pro or Highest Precision)**

1. Choose the plan on the plan screen (“See plans”, or Settings ▸ Subscription).
2. Right after the purchase (or “Restore purchases”) the app shows “Turn on AI for your AI plan”. It explains the AI's terms and where case documents go (to Anthropic, through the publisher's relay, which keeps only counts and credits).
3. Choose “Allow AI to read case documents you permit”. This one step turns on Online mode, “Use AI to write answers” and AI reading of case documents. Nothing is sent yet.
4. Open a case and ask a question. The first time, the case's permission sheet appears (see 4.7). Choose “Allow for this case”.

**B. With your own Anthropic key (any plan, including Workbench)**

1. Get an API key from your Anthropic account. Anthropic bills you directly.
2. Open Settings ▸ Online. Under the provider, paste the key into “API key” and press “Save key”. The key is kept in your Mac's Keychain and is sent only to Anthropic.
3. If you like, type a “Monthly limit for your own key (US$, blank = none)” and press “Set limit”.
4. Press “Turn on AI…” and choose “Allow AI to read case documents you permit”.
5. Open a case and ask a question. Allow the case when asked.

If you chose “Not now”, Ask names what is missing and offers “Turn on AI…”.

**Going back to Private.** A badge shows while Online is on. One click (“Switch to Private”) returns to Private. You can also use Settings ▸ Modules ▸ Connection: “Private” or “Online (your own key)”.

**The AI setting in Settings ▸ Modules.** Under “Answers” there is the switch “Use AI to write answers”. When it is on, a choice appears:

- “Fully private — no AI”: no AI is consulted for anything. Everything is built by the app's rules.
- “AI · evidence-gated (recommended)”: AI may be used, but only over your evidence. Every AI-written fact must cite a source in your archive or it is dropped.

If AI answers suddenly stop, check this first (see section 5).

### 2.5 Before you subscribe, and after a plan ends

Your work is never locked away or deleted by billing.

- Every case stays readable. Exports, complete backups, recovery, Help, the sample case and the privacy and erasure controls keep working.
- Creating, editing and analysing (adding documents, starting a case, running jobs, asking, writing in the case file) open the plan screen instead. Nothing is changed by that refusal.
- A payment that did not go through keeps your access during Apple's grace period. After it, the app says plainly that payment failed and offers “Update payment”.
- On a new Mac or after reinstalling, press “Restore purchases”. Credit packs come back too.
- Offline, the app keeps the last verified state of your plan until its own end date.

---

## 3. A tour of every screen

### 3.1 The main window and the sidebar

The window has a sidebar on the left and the current screen on the right.

| Sidebar item | Shortcut | What it is for |
|---|---|---|
| **YOUR WORK** (with “Change”) | — | Shows your profession. “Change” opens the profession chooser. Below it: Professional Jobs (in your words, for example “Guided steps”) and Review. |
| **Cases** (your word, e.g. “Matters”) | ⌘1 | Start a case with “New case…”, or open one to resume it. The case open here is the "active case" for Evidence, Search and Outputs. Also holds Projects (groups of cases) and the caseload triage. |
| **Evidence** | ⌘2 | Add and review documents: Sources, Subjects, Reading quality, Reading progress, and the import queue. |
| **Search** | ⌘3 | “Find words” or “Ask a question”. With a case open both look only in that case. ⌘5 opens “Ask a question” directly. |
| **Outputs** | ⌘4 | Saved answers, saved questions, the Notebook, work products, and “Export timeline, people or documents…”. |
| **Everything else** | ⌘6 | Every specialist screen: timelines, people, connections, findings, comparisons, Professional Jobs, studios, audit, receipts, conversion and archive analysis. |
| **Settings** | ⌘9 or ⌘, | All settings (see 3.15). |
| **Guide** (Help) | ⌘? | The searchable offline help. |

At the top of the window:

- **Home** (⌘Home) goes to the start screen.
- **Back and Forward** (⌘[ and ⌘]) move through the places you visited.
- **⌘K** opens the command palette. Type any screen or action name (old names work too, for example “Sources”, “Library”, “Answers”, “Ask”).
- **⌘\\** jumps back to the screen you were on before.
- Pressing **?** (when you are not typing) shows a card of shortcuts.

A greyed-out button always says why when you hover over it (and VoiceOver reads the reason), with the next thing to do.

### 3.2 The Cases list

The list shows every case, with what needs you next at the top (overdue tasks, untriaged cases, holds not acknowledged).

- “New case…” starts a case (also File ▸ New case…, ⇧⌘N).
- Choose a case to open it.
- A case that waits for review because its retention date passed is shown here too. Nothing is deleted automatically.

### 3.3 The case window

When you open a case, the window shows the case. Here is everything at the top.

**The first row**

| Control | What it does |
|---|---|
| ‹ Cases (your word) | Back to the list of cases (⌥⌘[). |
| The case's title and stage | The case's name and its stage (for example Intake, Triage, Open, In progress, On hold, Findings, Closed). |
| “Add documents…” | Adds files from this Mac straight into this case, in one step. |
| “Auto-fill this case” | Puts what was found in the case's documents into the chronology, People and Money, marked "not reviewed" until you accept it (see 4.6). |
| “Ask about this case” | Asks a question about this case without leaving it. Answers come only from this case's documents. |
| **Case** menu | “Return to the last source”, “Change professional context…” (or “Confirm professional context…” for an older case), “Professional context history”, “Procedure…”, “Show the case map”, “Show the case sections”, and the “Case maps” switch. |
| **Case tools** menu (your word: “Matter tools”, “Story tools”, “Claim tools”…) | The case's tools: your everyday ones first, the rest under “More tools” (see 3.6). Also ⌃⌘T. |

**The second row** shows the case's professional context (profession, assignment, country) and its procedure. For most cases the procedure is “General workflow”. Two pilot procedures exist (an Indian court-linked matter for lawyers, and an England-and-Wales investigation). They are marked “Pilot — not yet reviewed by a practitioner”.

**The window toolbar**

| Control | What it does |
|---|---|
| “Case map” / “Case sections” | Shows the case as a map, or as its sections (tabs). Nothing in the case changes. |
| Show as: “2D” / “3D Orbit” / “List” / “Table” / “Timeline” | The same records, as a flat map, a 3D map, a list, a table or a timeline. “3D Orbit” appears only when the 3D map is on (Settings ▸ Modules, “3D map”). |
| “Search case evidence” (your word) | Word-for-word search of this case's documents only (see 4.8). |
| “Saved views” | Open a view you saved, “Save view…”, or remove one. |
| “Show details” / “Hide details” | Shows or hides the inspector for the selected item (⌃⌘I). |

In a narrow window the “Case map | Case sections” switch may not fit. The Case menu always has “Show the case map” and “Show the case sections”.

### 3.4 The case map

A case opens on its map. The map shows the case's own records and how they link. It decides nothing and copies nothing. Opening, moving around or switching views reads your Mac only; nothing is sent.

**The map header** (always at the top):

- The question the case is to answer (“More” shows it all), and what the app could read.
- Counts: open questions, items awaiting review, outstanding requests, overdue actions. Choose a count to list exactly those items.
- “What changed” (with a number of new changes), “Next action”, “Search this case”, “Return to overview”.
- “Brief” — a summary of the case from its own records (purpose, the recorded position, what is unresolved, contrary material, next work). Nothing is ranked away and no AI is needed.
- “Readiness” — counts of the case's work states. There is no percentage and no verdict.
- “Changes over time” — every recorded version of the map. You can open one read-only, step through, compare, and see “Where track was lost”.
- “Draw the story” — draws every line your records prove (no AI), then, if the AI may read this case, asks it to suggest more lines (see 4.10).

**The view strip** (below the header). Each view keeps its own zoom, hidden items and collapsed groups. Use ⌃⌘← and ⌃⌘→ to move between them, and Back (⌃⌘[) / Forward (⌃⌘]).

| View | What it shows |
|---|---|
| **Story** | The whole case laid out the way your work reads it. Choose a layout under “Layout”: Story, Money trail, Issues and proof, Claims and sources, Timeline, Why it happened, or Family tree. “Replay the story” (⌃⌘R) shows the case in date order. |
| **Overview** | The questions and what is unresolved, with the items you placed. |
| **Questions** | Questions with their supporting and challenging material. |
| **People** | People and organisations, their statements and events. |
| **Evidence** | Documents, reports, points and exhibits. |
| **Money** | Money movements read from the documents, each in its own currency. These are what documents state, not verified payments. |
| **Chronology** | Events with their evidence. |
| **Work** | Actions and requests, with what they serve and wait for. |
| **Findings** | Report items and decided questions. |
| **Changes** | Items that changed since they were decided or carried, and items resting on changed evidence. |
| Your saved views | Listed at the end of the strip. Right-click to remove one. |

(For a journalist the word "story" also means a case. The **Story** view is the layout of one case; “Story tools” is the case's tools menu.)

**Filters next to the strip**

- “Find on this map” finds items by their words, even inside collapsed groups. It does not search inside documents; “Search case evidence” does.
- “Waiting for me” keeps only items that wait for you: not reviewed yet, pending review, deferred, or reopened.
- “Save view…” keeps the current view's kinds, filters, hidden items, collapsed groups and open frames under a name.

**On the map**

- Drag the background to move around. Pinch, or “Zoom in” / “Zoom out” (⌃⌘= and ⌃⌘-). “Fit all” shows everything; “Fit selection” shows the selected item and what links to it.
- Drag an item to move it. “Pin” keeps it where you put it.
- A collapsed group shows how many items it holds. Choose it to open it.
- Rest the pointer on an item or a line to see its card (kind, sources with pages, state, who recorded it). Space shows the card for the selected item; Escape hides it.
- A small link handle appears on the right edge of a card. Drag from it to another card to draw a line (see 4.10). With the keyboard press **L**.
- ⌘-click several items, then use Arrange (“Arrange the chosen items”, “Pin the chosen items”, “Unpin the chosen items”).
- “Fold branch” folds what hangs under an item into its card. “Place in frame…” puts an item into another item's branch.
- “Open as frame” (⌃⌘↩) opens an item as its own map. “Up one frame” (⌃⌘↑) or the breadcrumb returns exactly to where you were.
- The map shows at most 400 items in the visible area at once and says how many more there are. Zoom in or use the list for the rest.

**The map footer**

- “Export” — export the map as PDF with its relationship table, as PNG plus a CSV table, or the table alone. A picture alone is never exported without its table.
- “Legend” — explains every icon, line and state.
- “Reset view” — puts zoom, filters, hidden items, collapsed groups and positions back to the start. It changes no record.
- “Show unsupported suggestions” — also draws AI suggestions for which no passage was verified (labelled “Model hypothesis — no passage verified”).
- “Unlinked material” — what nothing links to.
- “Automatic lines you dismissed” — lines you hid, each with “Show again”.
- Counts of what is shown, in collapsed groups, filtered out and hidden, against everything in the case.

**The inspector** (the details panel on the right): what the item is, its recorded state, its exact wording, every source with its version and position (“Open source”), who recorded or proposed it, its review history and the actions available for it. Every action on the map is also in the inspector, so the list with the keyboard can do everything the map does.

#### The kinds of item on the map

| Kind (as shown) | What it is |
|---|---|
| Question | The case's question, or one of its issues (allegations, claims, red flags… in your profession's word). |
| Person or organisation | A person or organisation of the case. |
| Organisation | An organisation recorded on its own. |
| Event | A dated event. |
| Evidence | A document, report, point or exhibit. |
| Statement | A statement or interview. |
| Hypothesis or lead | An explanation or line of enquiry. |
| Contradiction | Two or more sources that disagree. |
| Action or request | A task, action or evidence request. |
| Finding or report item | Something selected for the report, or a decided question. |
| Investigator's note | Your own note. Never documentary support. |
| Money movement | An amount a document records as paid or received, in its own currency. |
| Approval | Who approved a payment or decision, as a source states it. |
| Group | A collapsed group of items. |

#### Labels you may see on map items

| Label | What it means | What to do |
|---|---|---|
| **“A1 — first issue: write it in Plan”** (or A2, A3…; shown as “not written yet” before 23 December 2026) | A starter issue that came from a case template and still holds the template's placeholder wording (for example “[Person] [did what] between [date]…”). It is not a real question yet. Its details say “Your first issue still holds the template's placeholder … Write what this case is to prove or answer under Case sections › Plan.” | Open “Case sections” ▸ the Plan tab (named “Plan & allegations”, “Plan & issues”, “Plan & claims” and so on), and write the issue in your own words. Or leave it if you do not need it. |
| “No question recorded yet” | The case has no question. | Record the case's question (Case sections ▸ Overview or the case header shows where). |
| “Open — not decided” | An issue with no decision yet. | Decide it when the evidence allows. |
| “Found in documents” (faded card) | A name read from the case's documents. It is a candidate, not a confirmed person. | “Add to the case” to make it a person of the case, or “Not a name” if it is not a name. |
| “Could not be read” | A document of the case the app could not read (failed scan, damaged or unsupported file). It was not searched or quoted. | Add a readable copy, or read it again from Sources. |
| “Incomplete: … could not be read” | A part of the case could not be read for the map. It is missing, not empty. | Choose “Refresh”. |
| “Nothing to map yet” | The case has nothing on it yet. | Do the next thing it names (usually “Add documents…”). |
| “Auto-filled · quote checked · not reviewed” | Added by Auto-fill. The quote was checked but no person has accepted it. | “Accept”, or “Accept all”, or leave it. |
| “Model hypothesis — no passage verified” | An AI suggestion with no verified passage. Shown only with “Show unsupported suggestions”. | Treat as a guess. |
| “Your link — no source cited” (dotted) | A line you drew as your own judgement. | Add a passage if you have one. |
| “Parents conflict — both shown” (red ✕) | Two records name different parents. Both are kept. | Decide in writing; the app never settles it. |

#### Review states (what a person decided)

| State | Meaning |
|---|---|
| No review needed | This kind of record needs no review. |
| **Not reviewed yet** | Nobody has reviewed it. It waits for you. |
| **Pending review** | Waiting for a decision (for example an open evidence request, or a possible same person). |
| Deferred | The reviewer chose to decide later. It still waits. |
| Reopened — a source changed | A source behind the decision changed. The earlier decision stays in the history. |
| Accepted on review | A reviewer accepted it. |
| Completed result | A completed result carried from a job. |
| Confirmed | Confirmed by a reviewer, with the reason and the versions of the sources. |
| Dismissed | Dismissed with a reason. Both sources are kept. |
| Rejected on review | Rejected. Kept, but not carried as accepted. |
| Withdrawn | Withdrawn with a reason. Kept in the record, no longer drawn. |
| Explained — a real difference | Two accounts differ for a stated reason without contradicting each other. |
| Unresolved — cannot be settled on the case material | Examined, but it cannot be settled on what is in the case. |

“Waiting for me” keeps the first four kinds of waiting state.

#### Evidence states (what the record holds)

| State | Meaning |
|---|---|
| Recorded | Recorded as stated. Not a judgement that it is true. |
| Not yet assessed | Never checked against a passage. Select a passage to check it. |
| Not supported by a verified source | For example a note, or an entry with no cited passage. |
| Source unavailable | The source is no longer in the case. Bring it back with “Review new documents”, or cite another source. |
| Restricted | The source is in the case but cannot be read under the access policy (for example marked privileged). Not shown or exported. |
| Needs review — changed since | A source changed since it was decided or carried. |
| Could not be read | The source could not be read. |

#### Lines on the map

Each line's style and arrow say its type. Solid, dashed or dotted lines, an arrow that ends on the item it points to, a ✕ where something challenges or contradicts, and a ✓ on an approval. Money lines are thicker for bigger payments (within one currency) and carry the amount in words. Size, position, colour and the number of links say nothing about whether something is proved.

| Line | Meaning |
|---|---|
| supports | The start item supports the other (a recorded stance, not proof). Solid. |
| challenges | Contrary evidence. Dashed. |
| mentions | Mentions it without a stance. Dotted. |
| qualifies | Limits or conditions it. Dashed. |
| linked — relevance not assessed | Linked, but nobody said how. Dotted. |
| attributed to | A statement or document is attributed to a person or organisation. |
| occurred before / after | Order from the recorded dates. Dashed. |
| possibly the same person (pending review) | Two people with the same name. Same name is not the same person. Dotted. |
| the same person (your recorded decision) | Your decision. The rows are not merged. |
| depends on | If the other changes, this one may need review. |
| requests evidence for / received in response to | An evidence request and what arrived for it. Arrival does not fulfil a request. |
| derived from | Carried from this passage. |
| supersedes | A later record replaces an earlier one (the earlier is kept). |
| selected for report | You selected it for the report. |
| placed here | Placed in a branch with “Place in frame…”. |
| money sent by / money received by (as recorded) | Payer and payee as the documents record them. Not a verified payment. |
| held, signed for, owned or controlled by (as recorded) | An account relationship, with its period and source. |
| approved (as recorded) | An approval as a source states it. Not a finding that it was proper. |
| named in this event | A dated event names this person. Being named is not taking part. |
| emailed (from the message headers) | E-mails between two case people (From to To or Cc). Blind copies are never shown. |
| related as the documents state | A relationship in the document's own words. |
| works for or belongs to (as recorded) | An organisation on the person's profile, with the quoted words. |
| parent of / married to or partner of | Lines you draw for a family tree, with their source. |
| belongs to this case | The case's own structure, drawn faint. |
| AI suggestion (violet, dashed, with a sparkle) | A line the AI suggested. It waits for your decision. |

#### 3D Orbit

When the 3D map is on (Settings ▸ Modules ▸ “3D map”; on by default), the case toolbar's “Show as” offers “3D Orbit”. The 2D map stays the default and is always available.

- “Full screen” opens the 3D map in its own window (Esc to leave).
- Right-click or hold a record for its menu: “Link to…”, “Add note…”, “Mark disputed…”, “Pin” / “Unpin”, “Hide from this view”. On a line you drew: “Mark doubtful…”.
- Hold and drag a record to move it. Drop it on another to link them.
- A disputed mark and a note are kept as case notes with your reason. Nothing about the item itself changes.
- “High-detail 3D models” draws some records as detailed models. It is off by default.

#### The Story view and replay

- The Story opens first. Your profession picks its layout: an investigator sees the question on top, people on the left, money from left to right, documents on the right and a timeline at the bottom; a forensic accountant sees the money trail; a lawyer issues and proof; a journalist or researcher claims and sources; a genealogist the family tree.
- “Replay the story” (⌃⌘R) shows each item on its date. Use “Previous step” and “Next step” (⌥⌘← and ⌥⌘→), the speed (1×, 2× or 4×) and the slider. With Reduce Motion on, it is a step-through.
- “Why it happened”: the app puts nothing on a cause. Drag an item onto People, Process, Policy or Place and systems yourself.

### 3.5 The case sections

Choose “Case sections” to see the case as tabs. Every tab works with AI off.

| Tab | What is in it |
|---|---|
| **Overview** | “This case at a glance” (the question, what limits what the app could read, how many contradictions and results wait, open evidence requests, the next step); “What changed since you last looked”; “Next steps”; “What the AI found in this case” (the AI's case picture, every line quote-checked: People, Organisations, Events, Relationships, Conflicts); **“Scan readings to check”**; **Contradictions**; **Drafts** (chronology, cast of characters, gaps and next leads, interview plan); **Stage** (“Move to …” with a reason). |
| **Plan** (“Plan & allegations”, “Plan & issues”, “Plan & claims”, “Plan & red flags”, “Plan & concerns”, “Plan & questions”, “Plan & points”) | The case's plan and its issues, with the evidence for and against each. This is where you write a template's starter issue (“A1 — first issue: write it in Plan”). |
| **Tasks** | Tasks with due dates, who does each, and their history. |
| **People & interviews** | People, roles, interviews and confirmed statements (“Plan interview”, “Record confirmation”, “Export statement for signature…”). |
| **Evidence** | The case's documents, exhibits and evidence requests (“Create request”, “Link received document”, “Record sent”, “Record reply”, “Draft request text…”, “Record decision”). |
| **Chronology & notes** | Your chronology entries (each with its passage), notes, “Mark verified…” and “Withdraw…”. |
| **Log & exports** | “Case file report…”, “Report as PDF or Word…”, “Your outputs”, the case log, “AI for this case” (with “Stop AI for this case”), Close or reopen, Retention, Conflict-of-interest check, and “Erase this case”. |

### 3.6 Case tools (the tools menu)

Open with the case's tools menu (“Case tools”, “Matter tools”, “Story tools”…) or ⌃⌘T. Your profession's everyday tools come first; the rest are under “More tools”.

| Tool | What it is for |
|---|---|
| Found in the documents | Everything found in the case's documents, with “Auto-fill this case” at the top and “Your outputs”. |
| Money | Record amounts as written, import a bank statement, change a kind, see what is not counted. |
| People in the case | People with roles, profile lines, interviews, work history. |
| Review AI findings | Everything the AI did in the case: AI findings (accept, reject, correct), Suggestions, Assistant, Study deeper. |
| AI assistant | The case's assistant mode and its proposals (accept, reject, defer). |
| Automation | What the case's rules may do by themselves: Manual, Suggestions or Configured execution. Never permission to send documents. |
| Way of working | The plan, questions and tasks in one place; templates (“Save as a template…”, “Use a template…”, “Manage templates…”). |
| Briefings | Named, ordered paths through the case for a reader; “Still current?”. |
| Closing and reopening | Closing positions, late material, reopening. |
| Team and work | Team members, assignments, absences, who could take work. |
| Team folder | Work through a shared folder with others (see 4.17). |
| Access | Who may do what: “Give a role…”, “Remove role…”. |
| Relationship patterns | How two items connect (“Find paths”, “Save pattern”). |
| History set | Earlier cases to compare or review, nothing copied. |
| Exchange files | Structured JSON in and out of the case; “Open a phone case…”. |
| Check against saved lists | Look for identifiers this case watches in other cases. |
| Data integrity report | Checks the audit chain and the kept originals for this case, and exports the report. |
| Study deeper, AI suggestions, Scope check | Parts of Review AI findings and Briefings, kept under their older names. |

### 3.7 Asking a question and reading the answer

You can ask in two places:

- In a case: “Ask about this case”. The question is asked over that case only.
- In the Search area: “Ask a question” (⌘5). With a case open it asks in that case (“This case”); choose “Whole library” to ask across everything.

Type the question and press Return or “Send question”. The left side of the Ask screen has “History” (past conversations), “Reference shelf” and “New”.

#### The parts of an answer

| What you see | What it means |
|---|---|
| **“AI's conclusion:”** | The AI's own short answer, in its own words. It is shown only if every date, amount and number in it is in a checked quote or in the app's own arithmetic. |
| **“Checked statements:”** | The statements the answer rests on. Each was checked word for word against its quote. Each has a numbered citation chip. |
| “The app's arithmetic (exact, computed on this Mac):” | Sums or differences the app worked out itself from quoted figures. |
| **“AI's conclusion, not fully checked:”** | The AI's short answer, shown though one figure in it (a date, amount, number or identifier) is not in any checked quote or the app's arithmetic. The line under it, “(Check before relying on it: …)”, names that figure. Check it in the sources before you use it. The checked statements below it are true to their quotes. |
| **“(The AI's conclusion is not shown: …)”** | The AI wrote a conclusion, but the app hid it, for the reason given. For example: “the AI's reply answers a different question”; “the AI did not say which question it answers”; “it reads like an instruction”; or a balance check that does not fit. The checked statements below it are still shown and still true to their quotes. |
| “Related evidence (checked statements; the AI's reply was not for this question, so they may not answer it):” | The AI answered another question. These statements are real but may not answer yours. |
| **“Stopped early: …”** | The reading stopped before the AI was done. The reason follows: “the AI used all N tool steps (the step limit)…”, “the cost ceiling … was reached…”, or “a part of the AI case picture failed — N documents were not read for the case picture”. The confidence is capped. |
| “The AI says this may not answer your question” | A second look said the checked answer may not address what you asked. |
| “The case's documents don't say.” | The AI read the case and found no statement answering the question. |
| “The AI's reading could not be confirmed against the documents — nothing is shown as found.” | The AI's reply did not check out. Nothing is presented as found. |
| “The app's own reading (rules, no AI) gives a different value — check the source:” | The app's rules found a different value from the AI. Open both. |
| “The machine reading of … is waiting for your check and was not read; it may hold the answer.” | A scan or recording reading waits in “Scan readings to check”. Check it, then ask again. |
| “Search results for “…”” | No AI wrote an answer (AI is off, not allowed, or failed). These are the best matching passages for you to read. |
| “Found in the record: …” | A labelled value read by the app's rules (for example “Classification: Class II”), with its line. |
| “Investigations Made Easy can't ground an answer to that yet.” | No passage supports an answer. A “Reason:” line follows. |
| “Not an answer — the closest passage in your documents” | The closest passage, shown so you can judge. It is not an answer. “Open at this passage” opens it. |
| “Needs review — a second, separate reading of the same evidence differs” | Two independent readings differ. Check the sources. |
| “Your reference shelf” / “From your reference shelf” | Passages from your reference shelf (laws, manuals). Never evidence. |
| “Not from your documents” | General knowledge, only if “Answer general questions too” is on. No sources, may be wrong, never part of the evidence or any export. |
| “You could ask next” | Suggested follow-up questions. |
| “Evidence for this answer” | Every cited passage. |

#### The Second AI check

On some answers a line appears under the answer while a second, separate AI reading runs in the background (with the same case permission). It runs when the answer needs a check: on Highest Precision, every answer; otherwise for example when the first reading found no statement, when the first conclusion was withheld, when the answer carries a conflict, when statements did not check out, or when the question compares figures.

| Line | Meaning |
|---|---|
| “Second AI check: waiting to start (…)” | Queued, with the reason. |
| “Second AI check: a separate AI reading of the case is under way (…)…” | The second reading is running. |
| “Second AI check: comparing the two readings…” | Comparing. |
| “Second AI check: the readings differ — an AI is deciding from the documents…” | They differ; an AI is deciding. |
| “Second AI check: an independent second reading agrees.” | Both agree. |
| “Second AI check: the two readings differed; an AI decided from the documents (checked against every quote).” | Decided; the decided answer is shown. |
| “Second AI check: the two readings differ and no decision checked out — check both against the sources.” | Unsettled. Read the sources yourself. |
| “Second AI check: could not finish (…)” | It stopped, with the reason. |
| “The text-only reading (the documents' own text, without page readings) agrees too / differs: …” | Highest Precision's extra reading. |

#### The Quality strip

Under the answer, one line sums up how far the evidence goes. For example:

`Confidence: strong · Evidence: passages 4, files 2 · Timeliness: newest 14 Jun 2024 · Conflicts: 0`

| Part | Meaning |
|---|---|
| Confidence: strong / moderate / weak | The evidence gate's own grading of how well the passages support the answer. It is not calibrated: read "strong" as "stronger than moderate", not as a probability. Check the citations. |
| Evidence: passages N, files M | How many passages and how many files the answer cites. “dropped K” means K statements were left out because they did not check out. |
| Agreement: X% | Shown only when some cited statements disagree with each other. |
| Timeliness | The newest evidence date, freshness, how much of the asked period is covered (“covers X% of window”) and gaps. |
| Conflicts: N | Conflicts found by the AI whose quotes the app checked. Rule-made hints are not counted. “Show conflicts found by AI (n) and rule hints (m)” lists them. |
| Stopped early: … | As above. |
| “Answered from X% of your archive” | Shown while documents are still being read. |

Below the strip:

- **“N documents cited · M distinct origins after copies”** — copies, forwards and shared wording count once. The app adds: “Distinct origins are not proven independent: separate documents can still repeat one original account.”
- **“Looking for evidence against this answer…”**, then either **“N passages may contradict this answer — check them”** (each with its sentence and “Open source”) or “Searched N other passages in M sources: none contradict this answer”. A passage that "may contradict" is a lead to read, not a finding.
- “What may be missing for this answer” — gaps the app noticed.
- “Ask using only these documents” with a date — asks again using only documents dated on or before a day.
- “How this answer was found”, “Technical details”, “Rank evidence” and “Why this answer?” — the workings, for the curious.

#### Actions on an answer

- Press a **numbered citation chip** to open the source at the cited passage (a recording opens at the cited time; an image shows the cited region).
- “This answer is wrong…” — write what is wrong. Your report is kept on this Mac, never sent. Export your reports from Settings ▸ Help & feedback if you want to share them.
- Copy, Save, Bookmark.
- Right-click an answer: “Save answer as text…”, “Export verifiable receipt (for checking later)…”, “Export proof bundle…”, “Challenge this answer with AI…”, “Draft a report paragraph with AI…”, “Send to DEVONthink” (when that connector is on).

### 3.8 The Evidence area

| Part | What it is for |
|---|---|
| **Sources** | Add folders (“Add Folder…”, or drop folders on the window) and files. “Read all folders” reads again. “Online tools…” (Online mode). The summary line counts files: read, partly read, “kept, no text read”, “could not be read”. “Needs attention” lists the files that need you, each with its reason and fix. |
| **Subjects** | What recurs across your documents; choose one to read its story. |
| **Reading quality** | How well each document was read. |
| **Reading progress** | What was read, what is still being read and what could not be read. “Technical details…” shows the reading engine. |
| Import queue | Files waiting to be read. |

The line at the top says whether a case is open and how many of its documents are in scope or excluded. “Open this case's evidence” opens the case's own Evidence tab.

**File states you may see in Sources**

| State | Meaning |
|---|---|
| Waiting to be read / Being read | In progress. |
| Read (no label) | Text read. |
| Partly read / Partly read (scan) | Some text read; part could not be. |
| Transcribed / Not transcribed yet | A recording's transcript is done, or not yet. |
| Sound not read on this Mac | A video (MKV or WebM) whose sound macOS cannot open. Kept with its length and tracks. |
| Not opened yet | An archive not yet opened. |
| Kept, not read | A kind of file the app keeps but does not read. |
| Needs password | A protected file. |
| Couldn't read | Reading failed, with a reason. |
| Left out | Excluded. |
| “kept, no text read” (in the summary) | Processed, but gave no text: a blank scan, a recording not transcribed. Not a failure. |

### 3.9 The Search area

- “Find words” searches passages. With a case open it searches “This case” only; choose “Whole library” for everything. Nothing widens by itself.
- Search syntax: plain words, `"a phrase"`, `-word` to exclude, `type:email`, `file:report`, `before:2024-06-01`, `after:2023-01-01`, `person:"Ann Lee"`, `org:acme`, `tag:urgent`.
- The coverage badge says how much of the archive was searched.
- “Ask a question” is described in 3.7.

### 3.10 The Outputs area

Saved answers (replayable, with their evidence), saved questions (“Saved”), the Notebook, work products (Handoff & Review), and “Export timeline, people or documents…” (CSV, Word or PDF, with a receipt). A case's own report is in its file ▸ Log & exports; “Open this case's report and exports” goes there.

### 3.11 Professional Jobs

Professional Jobs has three parts at its top: “Jobs”, “Guided workflows” and “Logs”.

- Your profession comes first; “Other professions…” lists the rest.
- Each job card says what it needs, what it produces and, if it cannot run, why and what to do. Press “Run”.
- “Open result” shows a result. Decide each row (Accepted / Rejected), or “Accept shown” / “Reject shown”, add a note, then “Save review”. “Mark completed” closes the review.
- On a reviewed row: “Include in report”, “Exclude from report”, “Add to case…” (“Add to chronology”, “Add as an open question”, “Add to money records”).
- “Review new documents” shows documents the case has not decided on. Nothing is included until you confirm.
- “Find a job” (⌥⌘F) and “Show all jobs”.

### 3.12 Review (sidebar)

“Resolve conflicts and follow up on missing evidence. Every decision is recorded and reversible; nothing changes your sources.”

- “Start review queue” steps through items one by one. Press a number key (1–9) to choose a decision, ← / → (or K / J) to move. “Exit queue” leaves.
- An expected-but-absent item is flagged: absence is not proof.

### 3.13 Everything else

“Your everyday tools” are listed first, named the way your profession names them. “Show all tools” lists every other screen. Every screen is also in the ⌘K palette.

| Group | Screens |
|---|---|
| Case analysis views | Timeline (dated events, what happened, a subject's story), People (one person, who connects, the chain between two), Needs attention (to resolve, gaps and patterns, what changed, facts by status, statements found), Findings, Competing Hypotheses, Cross-Doc Matrix, Compare Documents, Fund Flow, Email Threads, Transcripts. These read the whole library; a case has its own chronology, people and evidence. |
| Professional workspaces | Professional Jobs, DataLab, Reasoning Studio, HR Investigation, Privilege Log, SIU Report, Expert Report, Fact-Check, Evidence Review, Proof Argument, Emergency Binder, Dispute File. |
| Records and checks | Audit, Verify Receipt, Authenticity, Citations, Redaction, Convert. |
| Archive and analysis | Knowledge, Trends, Freshness, Query. |
| Settings and help | Settings, Guide, Constitution, Compliance Board. |

### 3.14 The reference shelf

Ask ▸ “Reference shelf”. Add folders of reference documents: laws, rules, manuals, guidelines. When your documents do not answer a question, or you ask what a rule or term means, the answer shows matching shelf passages in a separate block, “From your reference shelf”. Shelf documents are never evidence and never become part of a case. “Remove from shelf” removes a folder.

### 3.15 Settings

Open with ⌘, or ⌘9. Settings is a list of groups.

| Group | What is in it |
|---|---|
| Answering & modes | “Answer general questions too (clearly marked)”, “Show unconfirmed AI readings (marked)”, and how answers are built. “File-type reading guide” estimates reading time per file type. |
| Online | Provider, “API key”, “Save key”, “Remove key”, “Turn on AI…”, “Check credits”, “Buy … credits”, “Monthly limit for your own key (US$…)” and “Set limit”, the month's estimated spend, “Ask before every send”, “Daily limit (bytes…)”, “What was sent…”. |
| Your work | Your profession, what your cases are about, “Where you mostly work”, Pictures on the map. |
| Modules | “3D map”; “Answers” (“Use AI to write answers”, the AI choice); Connection (“Private” / “Online (your own key)”); the optional features by task (with “Transcribe audio & video”, on by default, and “More file types”); Retired; “Show engine components” (for support only). |
| Privacy | Privacy settings, including trusted timestamps (off by default). |
| Background maintenance | Tidies summaries while the Mac is idle (on by default; Off or Ask first). |
| Document reading | “Read text in images and scans”, “Managed evidence copies (keep originals reopenable)”, Messages, browser history and chat-export reading, **Encrypted e-mail (S/MIME)** with “Import key (.p12)…”. |
| Subscription | Your plan, “See plans”, “Restore purchases”, “Manage subscription”. |
| Your data | “Back up now…”, “Back up everything…” (the complete backup), “Check a backup…”, “Restore from a backup…”, “Move to a new Mac”, “Export signed snapshot…”, Encryption (“Show recovery key…”), sync through a folder, erasure. |
| Retention | Review dates for cases. The app never deletes on its own. |
| Help & feedback | The diagnostics the app keeps (no document text), and export of your “This answer is wrong” reports. |
| Legal & privacy | Terms, privacy policy and notices. |

The language: in this release the app is in English only. There is no language chooser. Your documents can be in any language.

### 3.16 The Help menu

| Item | What it does |
|---|---|
| Investigations Made Easy Help (⌘?) | The searchable offline Guide. |
| Get Started Guide | Ten steps from documents to an exported report. |
| Replay the Tutorial (Sample Case) | A guided walk on the sample case. |
| Replay the Case Map Tutorial | The case map path: question → document → passage → review → request → new evidence → revised view → report. |
| Replay the Smart Map Guide | Report → point → question → action → result → deeper point, then brief, search, money and history. |
| Case Map Keyboard Shortcuts | The map's keys. |
| Replay the Introduction | The first-start introduction. |
| Subscription, Trial and Cancelling | Plans and cancelling. |
| Manage Subscription (Apple Account)… | Opens Apple's subscription page. |
| Support (Privacy-Safe Bug Reports)… | The support page. |
| Privacy Policy… | The privacy policy. |

The app menu also has “Delete All My Data…”. It only opens Settings ▸ Your data, where a type-to-confirm step is the only way to erase everything.

### 3.17 The iPhone and iPad app

The iPhone and iPad app is a companion. It sends nothing over the network itself. AI answers are not offered on the phone; search there is plain word search.

| Tab | What it is for |
|---|---|
| **Start** | What the app is, “Open the sample archive (fictional)”, how to set up with your Mac, what needs your Mac, help if something goes wrong, the “3D map” switch, and Privacy (“Lock when I leave the app”, on by default). |
| **Cases** | Cases kept on the device itself, encrypted. No Mac, account or sync service is needed for them. |
| **Capture** | Scan documents, take photos and videos, record interviews (only with the agreement of the person recorded), add files from Files. Scanned text and recordings are read on the device. |
| **Review** | Check what was captured and read. |
| **Reports** | Make a case report as a PDF, kept with a receipt. |
| **Your archive** (under “With your Mac”) | Your Mac's archive through a sync folder. |
| **Snapshot** (under “With your Mac”) | Open a signed, read-only snapshot exported from the Mac. |

On an iPhone (or a narrow iPad window), Reports, Your archive and Snapshot are under **More**.

What needs your Mac: asking questions of your documents, case work on the archive, reports from the archive and reading new files of the archive.

---

## 4. Step-by-step workflows

### 4.1 Start a case

1. Press “New case…” (in Cases, in the File menu with ⇧⌘N, or in Professional Jobs).
2. Type the question the case is to answer, for example “Who approved the change to the delivery date?”. The title is taken from it unless you type one.
3. Under “How this case is worked”, check the profession, the assignment and the country. They are filled in from your preferences.
4. If you want starter tasks, choose a kind of case (subject) under “What it is about”, or one of “Your templates”.
5. Choose whether you work alone or with a team. The intake details are folded and optional.
6. Press “Create case”. The case opens on its map.

If you chose a template, its starter issues appear as “A1 — first issue: write it in Plan” and so on. Write them under Case sections ▸ Plan when you are ready.

### 4.2 Add documents

**Into a case (the quickest way)**

1. Open the case and press “Add documents…”.
2. Choose files or folders. They are read, join the case's workspace, and are included in the case in one step, each with an intake record.
3. A notice says how many were added and how many were not read. “Which files, and why…” lists each file not read, with its reason.

**Into the library**

1. Evidence ▸ Sources ▸ “Add Folder…”. Files are read where they are; nothing is moved or copied.
2. When the indicator reads “Ready”, everything is processed.
3. To bring library documents into a case, open Professional Jobs ▸ “Review new documents”, read the counts, and confirm. Nothing is included until you confirm.

**If AI is set up**, adding documents first asks whether AI may be used for that import (“Use AI for this import” or “Import without AI”). With AI, the text of those documents goes to Anthropic to label passages and write a first summary card. Choose “Import without AI” if the files may contain privileged material, because new files are not yet marked privileged.

**What the app reads**

| Kind | Formats | Notes |
|---|---|---|
| Documents | PDF, Word (DOCX, and older DOC), RTF, ODT, EPUB, plain text, Markdown, HTML, JSON, XML, logs | PDF pages without text are read by text recognition. |
| Spreadsheets | Excel (XLSX, and older XLS), CSV, ODS | Each row keeps its sheet and row. |
| Presentations | PowerPoint (PPTX); older PPT as text only | Keynote, Pages and Numbers text only with “More file types” on. |
| E-mail | EML, EMLX (Apple Mail), MBOX, Outlook MSG, PST and OST, Outlook for Mac OLM, Lotus Notes NSF, Outlook winmail.dat (TNEF) | Each attachment becomes its own document, linked to its message. The message's text names its attachments (“Attachments: …”). Scanned attachments go to “Scan readings to check”. |
| Encrypted e-mail (S/MIME) | — | Opened with your own key from the Mac's keychain (import it in Settings ▸ Document reading ▸ “Import key (.p12)…”). Without the key the message is kept and listed as encrypted. |
| Archives | ZIP, RAR, 7z | Opened and read file by file within safety limits. A password-protected member is named as not read. |
| Images and scans | PNG, JPG, HEIC, TIFF, WebP; SVG text | Read by text recognition. Quality follows the scan. Pictures inside Office files are read too; Windows drawings (EMF or WMF) inside them are not read. |
| Handwriting | Any scan or photo | The Mac cannot tell handwriting from print. A scanned or photographed page waits for a person's check unless Online AI judged it printed and read well. |
| Recordings | MP3, WAV, M4A, AAC, AIFF, CAF, FLAC, 3GP | Transcribed on your Mac by Apple's speech recognition while importing, when “Transcribe audio & video” is on (the default). Never sent online. |
| Video | MP4, M4V, MOV, AVI (sound transcribed); MKV, WebM (kept, sound not read on this Mac) | Convert an MKV or WebM to MP4 to have it transcribed. |
| Chats and device copies | WhatsApp, Signal and Slack exports; copies of Messages databases and browser histories | Read as conversations and visits. This Mac's own live Messages and browser data are never read. |
| Other | SQLite databases, property lists, some Windows forensic records | Read as tables and rows. |

Known reading limits in this release: Hindi speech is written in Latin letters; Arabic speech is transcribed only on a Mac that has an Arabic recogniser; a Bengali or Tamil PDF whose own text is broken is flagged for a person but not re-read from the page picture; handwriting cannot be told from print.

Every file ends in one recorded state: read, kept but not read, or failed with a reason. Nothing is silently skipped, and nothing is invented for an unreadable file.

### 4.3 Review machine readings ("Scan readings to check")

Some readings are used only after a person checks them: AI page readings, typed text, and risky machine readings (handwriting, unclear or wrong-language readings, readings a finding cites). Other readings of scans, photos and recordings are used at once, labelled **“Machine read, not checked”**.

1. Open the case ▸ Case sections ▸ Overview ▸ **“Scan readings to check”**. It says how many pages wait (“N pages waiting for your check — not used in the case until you approve them”).
2. If you want every reading checked, tick “Check every machine reading”. Otherwise only risky readings wait.
3. Press “Review next”. The review screen shows the **Original** on the left (“Fit page” / “Actual size”, “Open original”) and the reading on the right. “Why a person checks it:” lists the reasons.
4. Compare the whole page with the original.
5. Correct the text in the reading if needed. Type a “Reason for your changes (optional)”.
6. Fix the marks. The reader marks words it could not read as `[illegible]`, `[uncertain …]` or `[inaudible]`. Replace each with the words on the original, or hold the page. To add a mark: draw a region on the page, click a line box, or select words, then press “Add missed text”, “Remove spurious text”, “Mark crossed out” or “Mark unclear”. Type the words and “Resolve” the mark.
7. Then decide:

| Decision | When to use it | What happens |
|---|---|---|
| Tick “I compared the whole page with the original…” then **“Approve”** | The reading (with your corrections) matches the page. | The reading is used in the case, labelled approved. Your corrections are kept as a separate record; the original is never edited. |
| **“No readable text”** | The page truly holds no readable text. | Recorded; the page adds no text to the case. |
| **“Request a better copy…”** | The copy is too poor to read. | An evidence request is added to the case and the page is put on hold. When a copy arrives against the request, “Review the new copy” appears. |
| Type a reason, then **“Hold”** | You cannot decide yet. | The page waits, with your reason. |
| **“Withdraw”** (on an approved page, with a reason) | You approved it by mistake. | The approval is withdrawn and kept in the history. |
| **“Mark unclear”** (a mark) | A word or region cannot be read. | It must be resolved before approval. |
| **“Read again in …”** / “Another language” | “Possibly read in the wrong language” is shown. | The same original is read again on this Mac in that language, as a new draft to compare. |

8. Use “Previous page” and “Next page” to move. “Close” leaves.

For a **recording**, the screen says “Check a recording transcript”. Listen to the original, correct the words and approve in the same way.

### 4.4 Ask questions and read the answer

1. Open the case and press “Ask about this case” (or Search ▸ “Ask a question”).
2. Type the question in plain language. Press Return.
3. If AI is on and this is the first question in this case, the permission sheet appears (see 4.7).
4. Read the answer from the top: the AI's conclusion (if shown), then the checked statements, then any notes.
5. Press a citation chip to open the source at the passage. Read it.
6. Look at the Quality strip and any “may contradict this answer” passages.
7. If the answer is wrong, press “This answer is wrong…”.
8. To keep the answer, Save or Bookmark it. To put a passage in the case, use “Add to case chronology…” from the passage.

Tips:

- Ask one thing at a time. "When was Amendment 7 signed, and by whom?" works well.
- If the answer says the documents don't say, try Search with the exact word or number. If Search finds it and Ask does not, rephrase the question.
- “Ask using only these documents” with a date shows what was known by that day.

### 4.5 Contradictions

1. Case sections ▸ Overview ▸ Contradictions (or the Questions view on the map).
2. Press “Find contradictions”. The app's rules run on this Mac. They compare amounts in the same currency, payment counts against money records, dates of proceeding steps, ages, counts, who did an act, what recorded it, and prison terms. Finding nothing does not show that the documents agree.
3. With AI set up, “Look for conflicts with AI…” shows what would be sent, what is withheld (privileged and restricted documents never go), whether the case is read whole or in passages, and the cost. Press “Run the look” to send.
4. Each item shows every side with its quote and “Open at this place”. Labels: “Found by AI · quote checked”, “Hint (rule-made, not checked)”, or both.
5. Decide each item: “Confirm”, “Dismiss” (a reason is needed: different event, different person, changed estimate, transcription error, not enough context, or other), “Defer”, or “Need more evidence”. Other choices: “Record as an explained difference”, “Create follow-up action”.
6. A confirmed contradiction can go to the chronology (“Add to chronology”) or the report (“Include in report”), with every side's passage.

Keys: ⌥⌘↓ and ⌥⌘↑ move through the list; ⌥⌘Y confirms, ⌥⌘N dismisses, ⌥⌘L defers.

A decision is kept with the version of each document. If a document is revised, the item comes back as “Reopened because … changed”.

### 4.6 Auto-fill, and accepting or undoing its items

1. Open the case and press “Auto-fill this case” (or at the top of Case tools ▸ Found in the documents).
2. With AI set up, the AI first reads the case's documents (asked once per case; it uses credits). Without AI, only what an earlier AI reading found (if anything) is used, and the notice says so. Without AI the app finds little by itself.
3. Auto-fill then puts:
   - events into the chronology (each quote checked),
   - people into People (role “Other”, with the roles the documents give),
   - amounts into Money (amounts found outside bank statements stay out of the money figures until you accept them),
   - suggested next steps and questions for people into Tasks,
   - documents the case refers to but does not hold into evidence-request tasks,
   - links between your issues and the checked passages (marked not reviewed),
   - exhibit numbers with SHA-256 for professions that hand over an exhibit list,
   - a “Check for privilege: …” task for documents that read like privileged material (nothing is marked privileged and nothing is sent).
   It also runs the contradiction check.
4. Each added item is marked **“Auto-filled · quote checked · not reviewed”**, in the case and in every report, until you accept it.
5. Accept: “Accept” beside one item, or “Accept all”.
6. Undo: “Undo this auto-fill” withdraws everything the last run added that you have not accepted. Each item stays in the case history with the reason “Auto-fill run undone”. Accepted items are kept.
7. “Auto-fill after every new document” runs it by itself when documents are added. It is off by default because each AI run uses credits.

Auto-fill never decides a finding, an allegation's outcome, a request's fulfilment or an approval, never sends privileged material and never deletes anything.

### 4.7 Allowing the AI to read a case

The first time you use AI in a case, the sheet “Let the AI read this case?” appears. It lists:

- the documents that would go to Anthropic, with their count and size (about N tokens),
- the documents that are “Not sent” and why (privileged or restricted),
- the documents “Not read, or read only in part, on this Mac” (what was not read cannot be sent),
- the estimate of the first read and, on an AI plan, your credit balance,
- the AI's terms on retention and use.

If the case is larger than one AI read, the sheet says the case is sent **in parts** for each question.

- “Allow for this case” — sends the documents and your questions in this case. Your later questions in this case are sent without a further prompt.
- “Not now” — sends nothing. The app answers from your documents on your Mac.

You are asked again if the case's documents change, or if you switch between your own key and an AI plan.

To stop: Case sections ▸ Log & exports ▸ “AI for this case” ▸ “Stop AI for this case”. The case's background AI work stops too.

Outside a case, the app asks once per question: “The AI may search your archive and read the documents it finds for this question, up to N documents.” Choose “Let the AI read” or “Not now” (which shows the search results without AI).

### 4.8 Search one case's evidence

1. In the case, press “Search case evidence” (on the map: “Search this case” ▸ “Search case evidence”).
2. Build the search with rules (“All of these”, “At least one of these”, “None of these”, “Add rule”, “Add group”, then “Use these rules”), or type it: AND, OR, NOT, NEAR/5, brackets, `"a phrase"`, `invoic*`, `-draft`, `person:"Jane Doe"`, `type:email`, `file:report`, `tag:contract`, `exact:"A-17/B"`.
3. Dates say which date: `modified-`, `stated-` or `event-`, then `before`, `on` or `after` (for example `stated-on:2024-03`).
4. Amounts: `amount:>=50000` (any currency), `amount:INR>=50000`, `amount:1000..5000`, `currency:USD`. Currencies are never converted.
5. Read “What will be searched”, then press “Search”.
6. Results list every matching document with the passages marked. From a match: “Open source”, “Add to chronology…” or “Select for report”.
7. “What was searched” lists what was searched in full, in part, not searched, and excluded.
8. “Save search…” keeps it as a live search or a frozen result. “Check for new matches” shows what is new.

No match means no match in what was searched — nothing more.

### 4.9 Money

1. Case tools ▸ Money.
2. To import a bank statement: “Import bank statement…”, choose a CSV or tab-separated file, choose the account, confirm the period and currency, check the preview (change any row's kind), then “Import all rows”. All rows are recorded, or none if any is refused. The receipt says why rows were refused.
3. A statement that is already a case document (PDF, scan, Word): “From a case document…”.
4. By hand: choose the kind first, type the amount as written, optionally its day, reference, payer, payee and “Source document (optional)”, then “Record money…”.
5. “Bring in amounts found in the documents…” lists amounts already found. Those you tick come in unclassified (they count in no figure until you choose a kind).
6. “Change kind…” changes a record's kind with your reason. The original stays, out of every figure.
7. “N entries not counted: choose a kind” shows what the figures leave out.
8. For two look-alike records: “Same payment…” or “Two payments…”, with your reason.
9. “Who approved it…” records who approved a payment, with the words that say so.
10. The Money view on the map and the Fund Flow screen show the movements. Export with “Export the money report…” from the map's Export menu.

Amounts stay in their own currency and are never added across currencies. A matching amount in two documents is shown as a match for you to classify, never as proof.

### 4.10 Draw and correct lines on the map

1. Rest the pointer on a card; a link handle appears on its right edge. Drag it to another card. (Keyboard: select the item and press L, or “Link to another item…”, ⌃⌘L.)
2. Choose the kind of line. Optionally add “Words on the line” (up to 80 characters), how certain it is and when it holds.
3. Under “Where is this said?” type words from the passage, choose Find and pick the passage. Or choose “None — my own judgement” (the line is dotted).
4. Give your reason and press “Record link”.
5. To correct: “Revise link…”. To remove: “Withdraw link…” with a reason. Undo (⌃⌘Z) withdraws a line you just drew.
6. On a line the app drew from the records: “This automatic line is wrong…”. The line is hidden; the record itself is not changed.

**Draw the story:** press “Draw the story”. The lines your records prove are drawn at once. If the AI may read this case, the app shows what it would read and offers “Send and run” or “Only the lines my records prove”. The sheet “What was drawn” counts the lines. “Review them one by one”: ⌘↩ Accept, ⌘E Correct, ⌫ Reject, Space Later, Escape stops. A suggestion is never a finding.

### 4.10a Tasks and child tasks (the "mother" action and its child actions)

A case's work is a tree. Any task ("action") can have **child actions**, and each child can have children of its own — there is no depth limit, and an action can never become its own ancestor.

**Where:** on the case map (or in the List or Table view), select a task card — its kind reads "Action or request". Its details open on the right (Case details). The task's commands are there.

| What you want | What to do |
|---|---|
| Create a child action | Select the task ▸ **Create child action…** ▸ give it a title, purpose, deliverable, the person responsible and (if you have a team) a reviewer. Mark it *optional* if the parent may close without it. |
| See what holds a parent open | Select the parent ▸ open **Its child actions**. It counts the children that are blocked, waiting, unassigned, unresolved or waiting for review, and says "No required child holds it open." when none does. |
| Record what a child produced | Select the child ▸ **Record result…** (successful, partial, unsuccessful or inconclusive, with what was examined). The result goes back to the parent. |
| Send a result for review | **Submit result for review**; the reviewer accepts or returns it with a reason. Working alone, your own review is recorded and labelled *self-review* (unless the case's policy requires an independent reviewer — then it shows as an unmet requirement). |
| Close a parent | Possible when every **required** child is finished, or when you record an exception. An optional child never holds its parent open. |
| A source changed after a result | The app proposes once to reopen or supersede that finished work; you choose, with a reason. |

Every date on an action says what it is — your target, an external deadline (with who sets it), or a reminder — with its time zone. Edits, delegation, reassignment, deferral and cancellation are all recorded.

### 4.11 Chronology

- From a passage or a search match: “Add to case chronology…” (or “Add to chronology…”). The date is filled only when the passage states one full date.
- From a job result row: “Add to chronology”.
- From Overview ▸ Drafts: “Draft from the documents” (or “Draft with AI”), then “Add to chronology” on each item you accept.
- In Chronology & notes: “Open source”, “Mark verified…” (records that you checked it yourself), “Withdraw…”.
- Dates keep their precision. A month-only date stays a month.

### 4.12 People

- People in the case: Case tools ▸ People in the case ▸ “Add person or role”, “Add profile line”, “End role…”.
- Faded “Found in documents” cards: “Add to the case” or “Not a name”.
- Two people with the same name stay two items until you decide: “Record as the same person…” or “Record as different people…”. Neither merges them; “Withdraw decision…” undoes it.
- In the whole library: Everything else ▸ People, or Knowledge. Every automatic merge is listed under Knowledge ▸ Merged; “Unmerge” splits it.
- Interviews: People & interviews ▸ “Plan interview”, then “Record confirmation”, then “Export statement for signature…”. Overview ▸ Drafts ▸ Interview plan ▸ “Draft questions” proposes questions that rest on quotes.

### 4.13 Reports and exports

1. Choose what goes in: “Include in report” on reviewed rows, confirmed contradictions and items.
2. Open Case sections ▸ Log & exports.
3. Press “Case file report…” (Markdown) or “Report as PDF or Word…” (“Case file report as PDF…” / “Case file report as Word…”).
4. In “Issue this report”, choose the recipient, the language of the report's own words (English in this release), the template and the paper. The paper comes from the case's country; choosing another needs a reason.
5. Press “Preview…”, then “Save…”.
6. The report is checked against the current evidence, protected identities are kept out, and the export is recorded in the case log with its SHA-256 fingerprint.
7. Reopen the saved file to see what the reader will see.

Other exports: “Your outputs” (your profession's usual exports, one click each), the map's Export menu (map PDF with its relationship table, PNG plus CSV, money report, briefing, “Export the case package (read-only, whole case)…”), Outputs ▸ “Export timeline, people or documents…”, Case tools ▸ Data integrity report.

Every export goes through one route: frozen content, each citation re-checked, access re-checked, protected identities removed, the file written and read back, and the case log updated. A refused export is recorded too.

### 4.14 Requests for missing evidence

1. Case sections ▸ Evidence ▸ Evidence requests ▸ “Create request”: what is requested, the custodian, what it serves, the expected items and a due date.
2. “Draft request text…” prepares a letter for you to send. The app sends nothing.
3. “Record sent”, then later “Record reply”.
4. When a document arrives: “Link received document” (or “Link” on a suggestion).
5. “Record decision”: fulfilled, partly provided, refused, cannot be obtained or cancelled. Arrival alone never changes the status.

### 4.15 Share with your iPhone or iPad

**Give one case to someone (or to your own device)**

1. On the Mac: Settings ▸ Your data ▸ “Export signed snapshot…”.
2. Choose “One case, for someone”. Choose the case, type the recipient and the purpose, and tick “I may give this case's documents to this recipient”.
3. Decide on “Include original files” (off by default).
4. Read “What goes”. Only this case's permitted documents go; privileged and restricted documents never go.
5. Set a passphrase and export. Give the file and the passphrase separately. The recipient opens it under Snapshot and compares the key fingerprint you give them.
6. Record it under “Disclosure history” (“Record as sent”, “Record as received”). A copy someone holds cannot be withdrawn.

**Your whole library, for your own devices only**

Choose “My whole library, for my own devices”. Everything travels. Never give this to someone else.

**Keep notes, tags and scans in step (sync through a folder)**

1. On the Mac: turn on sync in Settings ▸ Modules if it is not shown, then Settings ▸ Your data ▸ Sync through a folder. Choose a folder in iCloud Drive or another Files location, and set a sync passphrase.
2. On the phone: Your archive ▸ “Choose sync folder…”, and pick the same folder.
3. Enter the same sync passphrase.

**Bring a phone case to the Mac**

1. On the phone, under the case's Devices and copies, send the case as a package with a passphrase.
2. On the Mac, open the case ▸ Case tools ▸ Exchange files ▸ “Open a phone case…”.
3. Type the passphrase and press “Check and show”. It shows items, findings, people and dated events. Nothing is stored yet.
4. Press “Import into this case…” and choose a folder for the originals. Each original is written byte for byte, named by its SHA-256, and never overwritten.

### 4.16 Working alone or as a team

- Alone: nothing to set up. You hold every role. Your review of your own work is recorded as self-review.
- As a team on one Mac: Case tools ▸ Access ▸ “Give a role…” (owner, investigator, reviewer, contributor or viewer) with a reason. Names are recorded on this Mac; they are not sign-ins.
- Assign work with “Create action…” ▸ “Responsible (a name; optional)”.

### 4.17 Teams across Macs (team folder)

1. Case tools ▸ Team folder ▸ “Create a team folder…” inside a folder everyone can reach (for example a shared drive). You are its first member.
2. Others choose “Join a team folder…”. Someone only asked to send files uses “Contribute to a team folder…”.
3. “Publish request” asks someone for files; “Share files with it…” adds files to the request.
4. “Read the team folder now” collects what came back. Each submission waits for you: “Include in the case” or “Decline…”.
5. “Share assignment” shares work. If two people change the same work at once, choose “Keep mine” or “Take theirs”.
6. “Unlink this folder” stops working through it. Nothing in the case is lost.

The folder is signed but not encrypted. Its own access controls decide who can read it.

### 4.18 Backup and restore

1. Settings ▸ Your data ▸ “Back up everything…” (the complete backup): the library, every original file, each with its SHA-256.
2. Write down the recovery key: Settings ▸ Your data ▸ Encryption ▸ “Show recovery key…” (asks for Touch ID or your Mac password). Without it, an encrypted backup cannot be opened by anyone, including the publisher.
3. To check a backup: “Check a backup…”.
4. To restore: “Restore from a backup…”. The app quits and restores when it opens again. The current library is kept in a “Before restore” folder. A backup made by a newer version is refused.
5. To move to a new Mac: “Move to a new Mac” walks you through four steps.

Keys, AI permissions and sign-ins are never in a backup. Before an update that changes how the library is stored, the app keeps a copy in a “Before update” folder.

### 4.19 Erase a case or a person

**Erase a case**

1. Case sections ▸ Log & exports ▸ “Erase this case”.
2. Type “Why erase (required)” and, if you like, “Legal basis (optional)”.
3. Tick “Also erase the documents only this case uses” if you want that.
4. Press “Erase case…”, then “Erase”.
5. The app completes the erasure and checks it is empty, or refuses and says why. A legal hold, a draft, or a document another case still needs blocks it until released.
6. The result lists backups made before the erasure and exports recorded from the case, so you can delete those yourself.

**Erase a person**

1. Everything else ▸ Knowledge (people) ▸ the person ▸ “Erase this person…”.
2. Type the reason and press “Erase”. Namesakes and evidence shared with other people are kept.

**Erase everything**: app menu ▸ “Delete All My Data…” leads to Settings ▸ Your data and a type-to-confirm step.

Not reached by erasure: your original files outside the app, backup files, exports, sync folders and Spotlight entries. Delete those yourself. Restoring an old backup does not undo an erasure: the app erases again any case or person that comes back.

### 4.20 Stop and forget a folder

Evidence ▸ Sources ▸ remove the folder. Choose “Stop watching (keep what was learned)” or “Stop and forget everything from this folder”. The second removes its files from the library and the app's stored copies, unless another source or a case still uses them.

---

## 5. What to do if…

Each entry says what it means and what to do.

### An answer says “Investigations Made Easy can't ground an answer to that yet.”

**What it means:** no passage in the documents in scope supports an answer. The “Reason:” line says more.

**What to do:**
1. Check the case's scope. Is the document in the case? Open Professional Jobs ▸ “Review new documents”, or add it with “Add documents…”.
2. Check Evidence ▸ Sources. A file that “could not be read” has no text to search.
3. Check “Scan readings to check”. A reading waiting there is not used yet.
4. Try “Search case evidence” with the exact word or number. If Search finds it, rephrase the question.
5. If AI is off, the app can only show passages and labelled values. Turn on AI (2.4) for answers that need reading what documents mean.

### The answer says “The case's documents don't say.”

**What it means:** the AI read the case and found no statement answering the question.

**What to do:** check that the right documents are in the case; look for unread files; ask a narrower question; try Search with an exact term.

### A file is “kept, no text read”

**What it means:** the file was processed but gave no text. Usually a blank scan, or a recording that was not transcribed. It is not counted as read, searched or quoted.

**What to do:**
1. Open Evidence ▸ Sources ▸ Needs attention to see the file and its reason.
2. For a scan: press “Read again” (text recognition can fail while the Mac is busy), or “Read with AI…” (Online mode), or re-scan with text, or add a readable copy.
3. For a recording: make sure “Transcribe audio & video” is on (Settings ▸ Modules), then read it again, or transcribe it in Transcripts.
4. If the original really holds nothing readable, you can record that.

### A file “could not be read”

**What it means:** reading failed. The reason is in Needs attention (hover “Technical details” for more).

**What to do,** by reason:

| Reason | What to do |
|---|---|
| Needs a password (PDF or archive) | “Enter password…”, type it, “Open”. A readable copy is added and linked; the password is not kept. |
| Password-protected Word, Excel or PowerPoint | The app cannot open these. Ask for an unprotected copy, or save one from the app that made it. |
| Password-protected file inside a ZIP | Ask whoever supplied it for an unprotected copy. |
| Damaged | Reading again will not help. Ask for a fresh copy. The damaged original is kept. |
| Empty | Ask for a complete copy. |
| Kind kept but not read | Add a PDF or text copy beside it. |
| Not taken in | Add a fresh copy with “Add Folder…”. |

“Request a copy” adds an evidence request for a readable copy to each open case that holds the file.

### A password-protected PDF

1. Open the document's source panel (“Where this came from”) or Sources ▸ Needs attention.
2. Press “Enter password”, type it and choose “Open”.
3. A readable copy is added, linked to the original, which is kept unchanged. The password is used once and not saved.
4. “Wrong password” lets you try again.

### An encrypted e-mail

**What it means:** an S/MIME message the app cannot open without your key. It is kept and listed as encrypted.

**What to do:**
1. Settings ▸ Document reading ▸ Encrypted e-mail (S/MIME) ▸ “Import key (.p12)…”.
2. Choose your .p12 or .pfx file and type its password. Press “Import”.
3. Read the messages again: Sources ▸ “Read all folders” (messages already kept are opened when read again).

### A reading waits for a check

**What it means:** a scan, photo or recording reading is in “Scan readings to check”. Until approved it is not used in the case, and answers may say “The machine reading of … is waiting for your check and was not read; it may hold the answer.”

**What to do:** open the case ▸ Overview ▸ “Scan readings to check” ▸ “Review next”, and follow 4.3.

### A recording was misheard

**What it means:** the speech recogniser wrote the wrong words. A transcript is what the speech model heard, not a certified record.

**What to do:**
1. If the transcript is in “Scan readings to check”, open it (“Check a recording transcript”), listen to the original, correct the words, resolve any `[inaudible]` marks and approve.
2. If it says “Possibly read in the wrong language”, press “Read again in …” with the right language.
3. For a case in another country, check the case's country (Case ▸ “Change professional context…”) and your “Where you mostly work” setting: recordings are read in that country's language first.
4. Known limits: Hindi speech is written in Latin letters; Arabic needs an Arabic recogniser on the Mac.

### The answer says “AI's conclusion, not fully checked:”

**What it means:** the AI's conclusion names a figure (a date, amount, number or identifier) that the app could not find in any checked quote or in its own arithmetic. Often the AI calculated it, or took it from another document. The line under it says which figure. Everything else in the answer checked out.

**What to do:**
- Open the sources and find that figure, or work it out from the quoted figures.
- Do not copy the figure into a report until you have checked it. A Second AI check may run by itself; wait for its line.

### The answer says “(The AI's conclusion is not shown: …)”

**What it means:** the AI wrote a short conclusion, but the app hid it because something in it did not check out. The reason is in the brackets. The checked statements below are still shown and still true to their quotes.

**What to do:**
- Read the checked statements and their sources. They are the evidence.
- If it names a document or part that is not cited, the AI pointed at something it did not quote. Check the cited documents.
- If it says the reply answers a different question, rephrase your question more plainly and ask again.
- A Second AI check may run by itself; wait for its line.

### The answer says “The AI reading did not come back”, or “The AI reading could not be used (…)”

**What it means:** the AI request failed. The answer falls back to search results (evidence only). The reason follows.

**What to do,** by the reason:

| Reason shown | What to do |
|---|---|
| “This Mac could not reach the AI service (network)” | Check your internet connection. Press “Try again”. Nothing was charged. |
| “The AI did not reply in time” | Press “Try again”. If it finished after the Mac stopped waiting, it may have been charged; the meter shows it after the next request. |
| “The AI service is limiting requests right now…” | Wait a minute, then “Try again”. |
| “the provider had an error” / “the provider's reply was cut off” / “could not be read” / “declined to answer” | Press “Try again”. A failed request is not charged on an AI plan. |
| “Anthropic refused the API key” | See "My key is refused" below. |
| “Your Anthropic account has no credit left” | See "Account credit or spending limit reached" below. |
| “Not enough credits left for this read” | “Buy credits…”, or wait for the monthly renewal. |
| “This read is larger than this plan allows at once” | “See plans…” for a plan with larger reads, or ask about a smaller set of documents. |
| “Today's AI limit for this plan is reached; it resets at midnight UTC” | Wait until tomorrow (UTC). |
| “The AI service has reached this month's capacity and is paused until the 1st (UTC)” | Wait, or use your own Anthropic key meanwhile. Nothing is charged. |

### Account credit or spending limit reached

**What it means:** a banner says “Your AI account has no credit — answers are evidence-only until it is topped up.” or “Your AI account has reached its spending limit — answers are evidence-only until the limit is raised with the provider or resets.” This is about your own Anthropic account, not the app.

**What to do:**
1. Sign in to your Anthropic account.
2. Add credit, or raise the spending limit set on that account. Or wait until it resets.
3. Or use an AI plan instead (AI Included, AI Pro, Highest Precision, or credit packs).
4. Ask again. Nothing was charged for the failed request.

If instead the app says “Not sent: your monthly limit for your own AI key (…) is reached”, that is the limit **you** set in the app. Raise it in Settings ▸ Online (“Monthly limit for your own key”, “Set limit”) or wait for the new month.

### My key is refused

**What it means:** Anthropic refused the API key. A banner says “Your AI provider refused the API key — answers are evidence-only until the key in Settings › Online is fixed.”

**What to do:**
1. Open Settings ▸ Online.
2. Check that you copied the whole key. Paste it again into the key field and press “Save key”.
3. Check in your Anthropic account that the key is still active.
4. Ask again.

### AI answers stopped, or I see only search results

Check these in order:
1. Is the app in Private mode? Look for the Online badge. Settings ▸ Modules ▸ Connection should be “Online (your own key)” or an AI plan should be set up.
2. Is “Use AI to write answers” on, and is the AI choice not “Fully private — no AI”? (Settings ▸ Modules ▸ Answers.)
3. Did you choose “Not now” on the case's permission sheet? Ask again and choose “Allow for this case”.
4. Did someone press “Stop AI for this case”? Allow it again.
5. Is your country one where Online AI is not offered?
6. Is there a banner about your key, credit or limit?

### I am offline, or I chose Fully private

**What it means:** nothing is sent. The app answers from your documents with its own rules: passages, labelled values and honest refusals. Everything else (reading, search, case work, reports, backups) works as usual.

**What to do:** nothing, unless you need AI answers. Then go online and check the list above. Your plan stays valid offline until its verified end date.

### A foreign-language document

**What it means:** documents in any language are kept, searched and read. Names, case numbers and quotes are never translated.

**What to do:**
- For a scan read in the wrong language, use “Read again in …” in the review screen.
- Set the case's country (Case ▸ “Change professional context…”) so scans and recordings of that case are read in its language first.
- To read a translation, open the document's details and press “Translate into English with AI…” (Online). A marked translation is added. Quote the original, not the translation.
- Known limits: a Bengali or Tamil PDF whose own text is broken is flagged for a person, not re-read from the page picture.

### A large case is "read in parts"

**What it means:** the case is larger than one AI read. The permission sheet says it is sent in parts for each question: every allowed document goes, part by part.

**What to do:** nothing special. Answers may cost more and take longer. To keep it smaller, exclude documents the case does not need (“Exclude ticked” in “Review new documents”, with a reason), or ask focused questions.

### The answer says “Stopped early: …”

**What it means:** the AI had to answer before it finished, because of its step limit, its cost ceiling, or because part of the case picture failed (some documents were not read for it).

**What to do:** read the answer with care (its confidence is capped). Ask a narrower question. If documents were not read for the case picture, ask again later; the case picture re-reads a document whose text changed.

### A picture or page failed to read

**What it means:** text recognition found little or nothing, or the AI page reading of a picture did not come back.

**What to do:**
1. Sources ▸ Needs attention ▸ “Read again”.
2. In Online mode, “Read with AI…” sends the page images (shown to you first). The transcription is added as its own marked document that names the original.
3. Tools ▸ Documents ▸ Improved text recognition lists weak scans and can save a searchable copy.
4. Re-scan at a higher quality, or ask for a better copy (“Request a better copy…” in the review screen).

### The case map is crowded

**What to do,** in any order:
- Switch to “List”, “Table” or “Timeline” under “Show as”.
- Use a focused view in the strip (Questions, People, Money…).
- Tick “Waiting for me” to see only what needs you.
- Use “Find on this map”.
- “Fold branch” on busy items; “Hide from this view”.
- “Open as frame” to work inside one item.
- “Arrange” to tidy a branch (it asks first; Undo puts things back).
- “Reset view” to start the view afresh. No record changes.
- “Save view…” once it looks right.

### Auto-fill is slow

**What it means:** with AI, Auto-fill first has the AI read the case's documents, then runs several steps (chronology, people, money, tasks, issue links, contradictions). A large case takes longest. A process line (“Auto-filling the case…”) shows progress.

**What to do:**
- Let it run. You can keep working.
- Check Evidence ▸ Reading progress: documents still being read are read first.
- Leave “Auto-fill after every new document” off, and run Auto-fill once after adding a batch.

### Importing or answering is slow

- Evidence ▸ Reading progress shows what is still being read.
- Settings ▸ Answering & modes ▸ “File-type reading guide” estimates time per file type.
- Turn off “Transcribe audio & video” (Settings ▸ Modules) for a faster import; recordings are kept and can be transcribed later in Transcripts.
- Scans and recordings take the longest. Answers are faster once reading has finished.

### A button is greyed out

Hover over it. The tooltip gives the reason (no documents in scope, nothing selected, a review not saved, no subscription, a hold in force, the case is closed) and the next step.

### The case map or case search shows an error

| Message | What to do |
|---|---|
| “The case map could not be read” | “Refresh”. If it fails again, use “Case sections”. |
| “Incomplete: … could not be read” | “Refresh”. The rest of the map can be used meanwhile. |
| “The new position was not saved” / “The view was not saved” | “Try again”. Your records are unchanged. |
| “Not marked as seen” | “Try again”. |
| A search that cannot be read | “Use the repaired query” if offered, then “Search”. |

### I cannot get back to the map after adding documents

Use the Case menu ▸ “Show the case map”.

### “Waiting for me” shows nothing / no item matches

Clear “Find on this map” and “Waiting for me”, or choose “Reset view”.

### A contradiction came back as “Reopened because … changed”

A document behind your decision was revised. Read the new version and decide again. Your earlier decision stays in the history.

### A template starter issue shows “A1 — first issue: write it in Plan” (or “A1 — not written yet”)

Write it in your own words under Case sections ▸ Plan (for example “Plan & allegations”), or leave it. It is not a real question until you do.

### Two different people were merged

Knowledge ▸ Merged ▸ “Unmerge”. Nothing is deleted. In a case, two same-name people are never merged; use “Record as different people…”.

### An answer is wrong

Press “This answer is wrong…” under it, write what is wrong and “Save report”. Open the cited source and check it. Your report stays on this Mac.

### The plan screen says the App Store did not answer

“The App Store did not return the plans and prices…”. Press “Try again”. Meanwhile reading, exporting, backing up, Help and the sample case work.

### I moved to a new Mac

Use Settings ▸ Your data ▸ “Move to a new Mac”, or a complete backup plus the recovery key. Then “Restore purchases” on the new Mac. The app asks for the recovery key the first time it opens there.

### I lost the recovery key or a passphrase

No one can recover it, including the publisher. If the old Mac still works, show the recovery key there (Settings ▸ Your data ▸ Encryption ▸ “Show recovery key…”) and write it down. A lost sync or snapshot passphrase cannot be recovered; make a new export with a new passphrase.

### The phone says "Wrong passphrase" or "The folder cannot be found"

- Use the sync passphrase set on your Mac (or the snapshot passphrase given by the sender), not the device's passcode.
- A moved or renamed folder: choose it again under Your archive. Nothing in it is lost.
- No connection: what is on the device still opens; changes are kept until the folder can be reached.

### I want support

Help ▸ Support (Privacy-Safe Bug Reports)…. Settings ▸ Help & feedback lets you save the diagnostics (counts, errors, timings, no document text) to a file you can look at before sending. Never paste document text or names into a report.

---

## 6. Privacy, what is sent where, and costs

### 6.1 What stays on your Mac

In Private mode (the default) your documents, the knowledge built from them, your questions and the answers never leave your Mac.

- The app reads your files in place. They are not copied to anyone.
- The library is encrypted on your Mac (AES-256). Its key is in your Mac's Keychain and is shown to you once as a recovery key. The publisher never receives it.
- Copies of originals the app keeps are encrypted with a key derived from the library key. Some working files (import receipts, notes, AI transcriptions, web captures, diagnostics, a temporary copy of an opened original) rely on FileVault — turn FileVault on.
- The app has no network permission itself. Only a separate, sandboxed helper can connect, and only when Online mode is on.
- There are no accounts, tracking, ads, analytics or telemetry. Diagnostics stay on your Mac unless you choose to send them.
- Recordings are always transcribed on your Mac and never sent.
- This Mac's own live Messages and browser data are never read.

### 6.2 What is sent when AI is on

| What | Where it goes | When |
|---|---|---|
| A case's allowed documents and your questions in that case | Anthropic (Claude). On an AI plan through the publisher's relay; with your own key directly. | After “Allow for this case”. Then your questions in that case are sent without a further prompt. |
| Background reads of the same documents: the Second AI check, the case picture and suggestions, AI page reading of hard pages (on Highest Precision every page), and the printed-or-handwritten check of scanned pages | Anthropic, the same way. | Covered by the same case permission. Some go through Anthropic's batch service, which answers later at a lower price. Page images cannot be masked. |
| Text of the documents in one import | Anthropic. | Only if you choose “Use AI for this import”. |
| Documents found for one question outside a case | Anthropic. | Only after “Let the AI read” for that question (at most 30 minutes). |
| A question's wording, to understand it | Anthropic. | Only your question and the names of the fields your documents hold — never document text. |
| Other previewed sends | Anthropic. | You see what would be sent first, unless you turned off “Ask before every send” and chose “Send and don’t ask again this session”. |
| Exchange rates | European Central Bank (currency and date). | Online tools, when you use them. |
| Company registry (GLEIF), court records (CourtListener) | That service (the name you search). | Online tools. |
| Sanctions lists (OFAC, UN) | Downloaded whole and searched on your Mac. The name you check is not sent. | Online tools. |
| A web capture | The website you enter. | Online tools. |
| Trusted timestamps (off by default) | A time-stamping server you choose (only a fingerprint and a random number). | If you turn it on in Settings ▸ Privacy. |

**Never sent:** material marked privileged, the identities of protected sources, the documents of any other case, and anything in Private mode.

**Masking.** When masking is on, names, e-mail addresses, phone numbers and long identifiers are replaced by placeholders, in documents and questions. Protected source identities are always masked.

**The record.** Every send is recorded on your Mac: Settings ▸ Online ▸ “What was sent…”. Erasing a case removes its AI permission and the text it sent from that record.

**What Anthropic keeps.** Anthropic's commercial API deletes inputs and outputs within 30 days by default, with stated exceptions, and does not use them for training. What Anthropic already received cannot be recalled.

**What the relay keeps (AI plans and packs).** The relay checks with Apple that your plan is active and passes requests on. It identifies you only by the App Store transaction number (pay as you go: a random number the app makes and keeps in your Keychain). It keeps only counts and credits: credits used each month and day, your packs and what is left, and how much the service spent. It never stores or logs a question, a passage, a recording or an answer.

**Countries.** Where Online AI is not offered (see 2.3), the relay also refuses requests from those countries.

### 6.3 The iPhone and iPad

The phone app sends nothing over the network itself. A sync folder's own service (iCloud Drive, Dropbox…) moves the encrypted files. Phone cases are kept in an encrypted database on the device. Text and speech recognition run on the device. The camera, microphone, speech recognition and Face ID are asked for only when first used. The app does not ask for location, contacts or your photo library.

### 6.4 How costs are counted

**On an AI plan or pay as you go**

1. Before reading a whole case, the app shows the estimate and your balance. It reads only after you confirm.
2. The relay holds the request's worst-case cost, sends it, then charges only the actual cost (whole credits, at least 1) and returns the rest.
3. A failed request costs nothing.
4. If you press “Cancel” while the AI is reading, nothing more is sent. If the AI had started, only what it used is charged.
5. After the read, the app says “This read was charged N credits (the actual cost). M left.”
6. Settings ▸ Online ▸ “Check credits” shows credits used and left this month, your packs, the reset date and the last request's cost.

**With your own Anthropic key**

1. Anthropic bills your account directly.
2. The app keeps an estimate on your Mac: “This month: about $X (estimated on this Mac from Anthropic's replies at its published prices; Anthropic's own bill is the record).”
3. Each reply is priced at the model that actually answered, and every successful reply is counted, including a reply that was refused or cut off (because Anthropic bills those too).
4. If you set a monthly limit, nothing more is sent once it is reached, until the next month or until you raise it.
5. Your Anthropic account may also have its own spending limit. When that is reached, see section 5.

---

## 7. Glossary

| Term | Meaning |
|---|---|
| A1, A2… — first issue: write it in Plan (earlier: not written yet) | A template's starter issue still holding its placeholder wording. Write it under Case sections ▸ Plan. |
| Accept / Accept all | Record that you checked an item and keep it. |
| Active case | The case open in Cases. Evidence, Search and Outputs look in it first. |
| Add documents… | Brings files straight into a case. |
| AI Included / AI Pro / Highest Precision | The AI plans (see 2.3). |
| AI's conclusion | The AI's own short answer, shown only if its figures check out. |
| Allow for this case | Your one-time permission for the AI to read a case. |
| Asserted | Stated in a document with a date. True that it was said; it may still be wrong. |
| Auto-fill | Puts what was found in a case's documents into its chronology, People and Money, marked not reviewed. |
| Auto-filled · quote checked · not reviewed | The mark on an Auto-fill item until you accept it. |
| Brief | A summary of a case (or branch) from its own records. |
| Briefing | An ordered path through a case for a reader. |
| Case map | The map of a case's records and their links. |
| Case sections | The case as tabs (Overview, Plan, Tasks, People & interviews, Evidence, Chronology & notes, Log & exports). |
| Case picture | What the AI recorded about a case while reading it: facts, people, events, open questions. |
| Case tools | The case's tools menu (your word: Matter tools, Story tools…). |
| Challenges | A line meaning contrary evidence. |
| Checked statements | The statements an answer rests on, each checked against its quote. |
| Citation | The exact source (file, page, row, time) a statement came from. |
| Confidence | The app's own grading of support (strong, moderate, weak). Not a probability. |
| Conflicts | In the Quality strip, conflicts the AI found whose quotes were checked. |
| Contradicted | Another source gives a conflicting version. Both are kept. |
| Corroborated | The same fact in two or more independent documents. |
| Could not be read | A file that failed to read, with a reason. Not searched or quoted. |
| Credit | US$0.01 of AI cost. |
| Credit pack | 500 or 2,000 credits that never expire. |
| Derived | Computed from stated facts (for example invoice date plus 30 days). |
| Distinct origins | How many separate sources an answer rests on after copies and forwards count once. |
| Draw the story | Draws the lines the records prove, then (with AI) suggested lines. |
| Entity | A real-world thing: a person, company, place, phone number or amount. |
| Evidence gate | The check before an answer is shown: show, soften, refuse or flag a conflict. |
| Evidence request | A record of what you asked a custodian for. The app sends nothing. |
| Exhibit number | A number given to a case document, with its SHA-256. |
| Find on this map | Finds items on the map by their words. |
| Frame | An item opened as its own map. |
| Fully private — no AI | No AI is used for anything. |
| Hint (rule-made, not checked) | A possible conflict the app's rules raised. Not a finding. |
| Hold | Keep a reading waiting, with a reason. Also a legal hold that blocks erasure. |
| Inferred | From indirect evidence only. A lead, not a fact. |
| Inspector | The details panel for the selected item. |
| Kept, no text read | A file processed with no text (a blank scan, an untranscribed recording). |
| Library | The app's encrypted database of everything it read and recorded. |
| Machine read, not checked | A machine reading used at once without a person's check. You can still check it. |
| Masking | Replacing names and contact details with placeholders before sending. |
| may contradict this answer | Passages that might go against an answer. Leads to read, not findings. |
| Model hypothesis — no passage verified | An AI suggestion with no checked passage. |
| Not a name | Your marking that a word the reader took for a name is not one. |
| Not an answer — the closest passage | Shown when nothing supports an answer. |
| Not from your documents | General knowledge, never evidence. |
| Not reviewed yet | Nobody has reviewed the item. |
| Observed | Directly visible in a structured source (an e-mail header, a timestamp). |
| Online / Private | Whether the app may send anything (Online) or nothing (Private, the default). |
| Passage | A small slice of a document. |
| Pay as you go | Using credit packs with no subscription. |
| Pending review | Waiting for a decision. |
| Pin | Keep an item where you placed it on the map. |
| Privileged | Marked as legally privileged. Never sent, refused in exports. |
| Professional context | A case's profession, assignment, country and procedure. |
| Protected identity | A confidential source's name, removed from every export and send. |
| Quality strip | The one-line summary under an answer. |
| Read in parts | A large case sent to the AI part by part for each question. |
| Readiness | Counts of a case's work states, with no percentage. |
| Recovery key | The key that opens your library on another Mac. Keep it safe. |
| Reference shelf | Reference documents (laws, manuals) shown apart from evidence. |
| Relay | The publisher's service that passes AI plan requests to Anthropic and keeps counts. |
| Reopened — a source changed | A decided item whose source changed. |
| Reset view | Puts the map view back to its start. Changes no record. |
| Scan readings to check | The case section where machine readings wait for a person. |
| Second AI check | A separate AI reading that checks an answer. |
| Snapshot | A signed, read-only export for the iPhone or iPad. |
| Stopped early | The AI had to answer before it finished. |
| Supports | A line meaning a recorded stance for. Not proof. |
| Team folder | A shared folder for working on a case across Macs. |
| Text-only reading | Highest Precision's extra reading of the documents' own text, without page readings. |
| Turn on AI | The one step that turns on Online mode and AI reading. |
| Unverified evidence link | A quote that could not be found again in the current source. |
| Waiting for me | The map filter for items that wait for you. |
| Workbench | The base plan (own Anthropic key for AI). |
| What changed | A case's changes since you last marked them seen. Seeing is not reviewing. |

---

## 8. Keyboard shortcuts

### Everywhere

| Keys | Action |
|---|---|
| ⌘1 | Cases |
| ⌘2 | Evidence |
| ⌘3 | Search |
| ⌘4 | Outputs |
| ⌘5 | Ask a question |
| ⌘6 | Everything else |
| ⌘7 | Timeline |
| ⌘8 | Reading progress |
| ⌘9 or ⌘, | Settings |
| ⌘K | Command palette |
| ⌘\\ | Back to the previous screen |
| ⌘[ / ⌘] | Back / Forward through visited places |
| ⌘Home | Home |
| ⇧⌘N | New case… |
| ⌘? | Help |
| ? (when not typing) | Shortcut card |
| Return | Send the question (in Ask) |
| ⌘S | Save (in forms that have a Save button) |

### In a case

| Keys | Action |
|---|---|
| ⌥⌘[ | Back to the list of cases |
| ⌃⌘I | Show or hide details |
| ⌃⌘T | Case tools |
| ⌃⌘N | Next action |
| ⌃⌘B | Back to where you were (after a next action) |
| ⌃⌘U | What haven't we considered? |

### On the case map

| Keys | Action |
|---|---|
| ⌃⌘← / ⌃⌘→ | Previous / next view |
| ⌃⌘[ / ⌃⌘] | Back / Forward (views and selection) |
| ⌃⌘= / ⌃⌘- | Zoom in / out |
| ⌃⌘Z | Undo a move, pin, Arrange, or a line you just drew or revised |
| ⌃⌘↩ | Open as frame |
| ⌃⌘↑ | Up one frame |
| ⌃⌘R | Replay the story / stop replay |
| ⌥⌘← / ⌥⌘→ | Previous / next date in a replay, or earlier / later version |
| ⌘⎋ | Return to current (from a recorded version) |
| L | Link the selected item to another |
| Space | Show the selected item's card |
| Escape | Hide the card |
| Arrow keys | Move to the nearest item (map) or select (list) |
| Tab / Shift-Tab | Move between header, strip, map or list, inspector and footer |
| Space or Return (list) | Open a collapsed group |
| ⌃⌘L | Link to another item… (in the details) |
| ⌃⌘O | Open source (in the details) |
| ⌃⌘W | Close the details |

### Reviewing AI suggestions one by one

| Keys | Action |
|---|---|
| ⌘↩ | Accept |
| ⌘E | Correct |
| ⌫ | Reject |
| Space | Later |
| Escape | Stop |

### Contradictions

| Keys | Action |
|---|---|
| ⌥⌘↓ / ⌥⌘↑ | Next / previous item |
| ⌥⌘Y | Confirm |
| ⌥⌘N | Dismiss |
| ⌥⌘L | Defer |

### Other screens

| Keys | Where | Action |
|---|---|---|
| ⌥⌘F | Professional Jobs | Find a job |
| ← / → or K / J | Review queue | Previous / next item |
| 1–9 | Review queue | Choose a decision |
| Esc | 3D full screen | Leave full screen |

---

*This guide describes the app as built on the `investigations-next` branch in December 2026. Where the app's screen says something different from this guide, the screen is right.*
