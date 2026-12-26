# The map that tells the story: design (2026-12-09)

**What the owner asked for (their own words, 2026-12-09):** "map functionality is not proper what i have said, it not showing
the connections of objects of maps with lines, and other images by which the map itself tell the tale of the whole case or
work or etc with a single glance, research on all historical investigations and see how it solved, with that inspirations
try to build the map where the ai will automatically do the case or work or etc jobs, flow, draw, emoji or which is best
explaining that job or case or work. also manually user can do that as well or correct; put hover effect on each object on
the maps as well as put animations in each line or drawing or each thing on map by which the map itself tell user with more
ease."

**Status:** design only. No code has been changed. It builds on the smart map (M1–M9, S1–S18) and
`docs/MAP_FIRST_UI_PLAN_v1.1_2026-12-01.md`, and does not replace them. Every rule in that plan's §2 ("Rules that do not
change") still applies.

---

## Part 1: what the map does today, and why the lines are missing

### 1.1 The pieces

| File | Role |
|---|---|
| `Kalsmritikosh/Investigate/CaseFile/CaseMapProjection.swift` | Pure projection: case records become typed nodes and links (`CaseMapProjector.project`) |
| `Kalsmritikosh/Investigate/CaseFile/CaseMapService.swift` (≈ lines 300–400) | Reads the parts (case file, documents through custody, contradictions, hypotheses, requests, investigator links, money, money ledger, reports), projects, places |
| `Kalsmritikosh/Investigate/CaseFile/CaseMapLayout.swift` | Stable world-coordinate layout. Questions and hypotheses are anchors; linked items go in rings around them; unlinked items go in bands below (`placeNew`, `arrangeScope`) |
| `Kalsmritikosh/Investigate/CaseFile/CaseMapFrames.swift` | Recursive frames: any record opened as a focus, showing its typed relations |
| `Kalsmritikosh/Investigate/CaseFile/CaseMapGraphRules.swift` | `CaseMapZoomDetail` (semantic zoom), `CaseMapVisual` (MAP-11 line rules), `CaseMapFolds` |
| `Kalsmritikosh/Investigate/CaseFile/CaseMapViewFilter.swift` | The view strip (Overview, Questions, People, Evidence, Money, Chronology, Work, Findings, Changes) and coverage counts |
| `Kalsmritikosh/UI/CaseMapCanvas.swift` | The SwiftUI `Canvas` that draws it, plus the equivalent `CaseMapList` |
| `Kalsmritikosh/UI/CaseMapWorkspaceView.swift` / `CaseMapWorkspaceModel.swift` / `CaseMapInspector.swift` | Workspace, selection, legend, inspector ("Link to another item…", "Link to allegation…") |
| `Kalsmritikosh/Investigate/CaseFile/CaseAIAssist.swift` | Optional AI proposals (`CaseAITaskKind.links`, `.organize`, …) stored in `case_ai_proposals` |

### 1.2 Node kinds and link kinds that exist

- **`CaseMapNodeKind`** (12): question, person, event, evidence, statement, hypothesis, contradiction, action, finding,
  note, group, money. Each has an SF Symbol (`symbol`): `questionmark.circle`, `person.crop.circle`, `calendar`,
  `doc.text`, `quote.bubble`, `lightbulb`, `exclamationmark.triangle`, `checklist`, `checkmark.seal`, `note.text`,
  `square.stack.3d.up`, `banknote`.
- **`CaseMapRecordKind`**: the canonical record behind a node or link origin. Node records are caseFile, allegation,
  person, document, exhibit, interview, addendum, journal, hypothesis, contradiction, request, task, reportItem, report,
  reportPoint, moneyTransaction, moneyAccount and moneyRecord. Origin-only records include allegationEvidence, workLink,
  frameMember, actionDependency, identityDecision, accountRelation, rule and others.
- **`CaseMapLinkType`** (21): supports, challenges, mentions, attributedTo, occurredBefore, occurredAfter,
  possibleSamePerson, dependsOn, requestsEvidenceFor, receivedInResponseTo, derivedFrom, supersedes, selectedForReport,
  placedIn, moneyFrom, moneyTo, samePersonDecided, qualifies, relevanceUnassessed, accountRelation. They fall into six
  `Family` values: evidence, identity, event, work, financial and arrangement. Each type has a `stroke` (solid, dashed
  or dotted) and is either directed or undirected. Only the `drawable` types can be drawn by hand. The SQL CHECK on
  `case_map_links.link_type` (SchemaMigrations.swift ≈ line 8387) allows only the original 13.
- **Each link carries** `origins` (the records it comes from), `sources` (`CaseMapSourceRef`: version, object, block,
  quote), `assertedBy` (investigator, rule or model), `review`, `status`, `basis` (in words), `certainty` and `validity`.
  This is already the evidence-bound link the owner's rules require. The rendering simply does not show it.

### 1.3 Where links come from

Links are **only ever** made where one stored record names both ends (`CaseMapProjector.project`, lines 704–1470):

| Link | Made from |
|---|---|
| document/exhibit/note → allegation (supports, challenges, mentions, qualifies, relevanceUnassessed) | an evidence-grid row (`s.grid`) |
| exhibit → document (derivedFrom) | the exhibit's `sourceRef` |
| statement → person (attributedTo); statement → document (derivedFrom) | the interview's `personID` and its transcript/recording refs |
| addendum → statement (supersedes) | the addendum |
| chronology entry → document (derivedFrom; mentions for a note) | the journal entry's citations |
| document → hypothesis (supports/challenges) | the hypothesis evidence rows |
| contradiction → document (derivedFrom, one per side) | the contradiction's sides |
| request → allegation/hypothesis; document → request (receivedInResponseTo) | the request and its receipts |
| task → parent task or the case (derivedFrom) | **only tasks with an action contract** (`contractByTask`, line 1155) |
| report item → allegation / document | the report selection |
| report / point / work links / dependencies / frame members | the v176/v177 report ledger |
| money transaction → person (moneyFrom/moneyTo) | FundsTrace parties, **only when a case person row has the same `entityID`** |
| money record → account; account → person | the S7 money ledger |
| person ↔ person (possibleSamePerson / samePersonDecided) | the same-name rule or a recorded identity decision |
| any → any | the investigator's own `case_map_links` |

Nothing is inferred. That is correct and must stay so. However, **a great deal of structure the case already records
is never turned into a link**:

1. **Allegations are never linked to the case question.** The case node (`caseFile`, kind `.question`) and each
   allegation (`.question`) are added independently (lines 804–819), with no link between them.
2. **Tasks without an action contract have no link at all.** Template tasks are created by
   `CaseFileService` (line 188) with `primaryIssueID: nil` and no contract, so nothing connects them to the case or to
   a question.
3. **People are never linked to documents, events or each other** unless an investigator built an interview, a grid
   row, a money party or a hand link. The ingest ledger holds `event_entities` (event ↔ entity), `relationships`
   (sent, received, paid, emailed, contracted, owns, manages, reportsTo… each with `source_object_id`; see
   `Core/Models/Relationship.swift`), and `email_participant_occurrences` (from/to/cc per message, with `entity_id`).
   None of these reach `CaseMapInput`.
4. **A person's organisation and relationships** (`CasePersonAttribute` kinds `.organisation` and `.relationship`, with
   origin, source version and quote) are only shown in the profile.
5. **Approvals** (`CaseApproval`, v228) appear only as wording lines on a money record (`CaseApprovals.mapLines`). There
   is no approval node and no approver → payment line.
6. **Time order.** `occurredBefore` and `occurredAfter` exist, but no rule ever produces them. The Chronology view has
   no time axis. It is the same ring layout.
7. **AI link proposals** (`CaseAITaskKind.links` → `case_ai_proposals`, payload type/from/to/reason with verified
   citations) are never drawn while pending. Once accepted, `apply` (CaseAIAssist.swift ≈ line 1342) writes a plain
   investigator link whose rationale holds the provenance text. Its citations are **not** carried onto the drawn link:
   the projection gives investigator links `sources: []` (line 1440).

### 1.4 Why the walked matter (`docs/evidence/gui-walk-2026-12-08/41-matter-opened.png`) shows boxes and no lines

The screenshot shows 7 items: the case question ("Was the supplier paid twice, and who approved it"), allegation A1
(still the template placeholder "[Party] [breached / did] [what] on [date]."), and five template tasks. The header reads
"Read: 0 · Partly read: 0 · Not read: 0".

- With no document read, there are no grid rows, citations, receipts, money or contradictions, so none of the
  evidence links can exist.
- The case → A1 link does not exist in the projection (gap 1).
- The five tasks have no contract and no question, so they have no link (gap 2).
- So 7 nodes and **0 links**. `CaseMapLayout` puts the two questions on the anchor row and the five unowned items in
  the band below. That is exactly the picture in the screenshot.
- "43 record(s) in 9 store(s) the map does not show" is the GRAPH-06 coverage line (`CaseMapViewFilter` coverage,
  `CaseMapGraphRules` + `CaseDataInventory`). It counts rows in registered case stores the map does not draw as items:
  work log (`case_actions`), contact log, hold notices, redactions, review batches, conflict checks, credibility, and
  others. *Inference (not measured):* on a freshly templated matter these are mostly the work-log rows written when the
  template created the matter. That makes the line accurate but alarming, and it reads like missing story.

Even in a rich case, the story is hard to see, because of how the canvas draws.

### 1.5 What the canvas draws today (`CaseMapCanvas.draw`)

- **Cards:** every card is the same 180×54 rounded rectangle (`CaseMapLayout.nodeWidth/Height`), filled with
  `controlBackgroundColor` and a grey 1 pt border. Notes have a dashed border. Each card shows the kind's SF Symbol, the
  kind label, the title and a status symbol. The only colour is the accent on the selection. Nothing distinguishes a
  person from a payment at a glance except a 14 pt glyph.
- **Links:** straight segments, all in `secondary.opacity(0.7)`, all 1.2 pt wide (`CaseMapVisual.lineWidth`). The dash
  comes from the stroke family. The arrowhead is an open chevron placed **30 world units from the target's centre**.
  Cards are drawn *after* links and are 90 units half-wide, so on any mostly horizontal link the arrowhead lies under
  the target card and **is invisible**. Parallel links between the same two cards overlap exactly. Link labels are a
  fixed 9 pt `type.label` at the midpoint, shown only at scale ≥ 0.6. Money links do not show the amount, and nothing
  marks a contradiction.
- **Hover:** none (no `onContinuousHover`). **Animation:** none on the canvas. `CaseMapMotion.animation(reduceMotion:)`
  is used only for the drawer.
- **Scale:** `cull` draws at most 400 visible items (`drawCap`). Links are drawn only between drawn items. Semantic zoom
  has four levels. Accessibility children exist for nodes, links and groups. The list is the equivalent view.

**Bottom line:** the data model is already evidence-bound and rich. What is missing is (a) deriving the links that the
records already prove, (b) a visual grammar so kinds and relations read at a glance, and (c) story layouts, hover,
motion and a guided "draw the story" step.

---

## Part 2: how investigators have drawn cases (research)

Web sources were checked on 2026-12-09 and are cited inline. Points marked *(general knowledge)* rest on
well-established professional practice and were not re-checked on the web for this document.

| Method | Question it answers | Visual grammar | Why it was decisive |
|---|---|---|---|
| **Incident / "murder" board** *(general knowledge)* | Who, what, where, and what we still don't know | Photos of people and places pinned up; string between them; a map; a time strip; open questions on cards | Puts the whole case in one field of view for a team briefing. Gaps are visible as empty space. Its weakness is that string carries no source, which is exactly what this app must fix. |
| **Anacapa charting / association matrix** (Harper & Harris, 1975) | Who is connected to whom, and how strongly the record shows it | A square matrix (entities × entities, with link codes in the cells) turned into a chart: circles for people, boxes for organisations, **solid line = confirmed, dashed = suspected/unconfirmed**. Organisations are drawn as enclosures. | It was the predominant law-enforcement network method for decades. The matrix comes first and the chart is built from the matrix, never drawn freehand. Its known limit: "the charts don't analyze anything themselves" (Sparrow 1991). Sources: [UNODC Criminal Intelligence Manual for Analysts](https://www.unodc.org/documents/organized-crime/Law-Enforcement/Criminal_Intelligence_for_Analysts.pdf); [Wikipedia: Link analysis](https://en.wikipedia.org/wiki/Link_analysis); [Anacapa Sciences: law enforcement](http://www.anacapasciences.com/projects/completed/lawenforcement/); [Xu & Chen 2004, shortest-path link analysis](https://cis.bentley.edu/jxu/files/Journals/2004_DSS.pdf) |
| **i2 Analyst's Notebook** | The same, at scale, with transactions and calls | An icon per entity type; links with **arrows for the flow of money or the instigator of a call**, undirected for association; **dotted line for tentative information**; labels on links (amounts, dates); several links merged into one with a summed label; theme lines (a timeline per entity); animations in newer versions | It is the global standard chart format in police and financial intelligence. Direction plus amount on the line lets a reader follow money without a table. Sources: [IBM i2 Analyst's Notebook User Help 9.2](https://www.ibm.com/docs/en/SSJSV9_9.2.4/pdf/analysts_notebook_pdf.pdf); [Wikipedia: Analyst's Notebook](https://en.wikipedia.org/wiki/Analyst%27s_Notebook); [i2 tutorial (Ninja Analytics)](https://www.ninja-analytics.com/post/an-i2-analysts-notebook-tutorial) |
| **Timeline / sequence-of-events chart, "theme lines"** | What happened in what order, and who was where | A horizontal time axis; one lane per person or thing; events as marks on the lane; links between lanes for meetings or calls | Sequence reveals opportunity and impossibility (an alibi, or an order of approvals). i2 theme lines are this method. Anacapa also supplied "event charts" for homicide investigations ([Anacapa Sciences](http://www.anacapasciences.com/projects/completed/lawenforcement/)). |
| **Money flow ("follow the money")** | Where the money came from and where it went | Accounts and people as nodes; **directed arrows labelled with amount and date**; usually laid out left (source) to right (destination) | Watergate: the $25,000 Dahlberg cashier's check found in a burglar's bank account tied the break-in to CRP funds. The famous phrase itself comes from the 1976 film, not from Deep Throat ([Wikipedia: All the President's Men (film)](https://en.wikipedia.org/wiki/All_the_President's_Men_(film)); [Media Myth Alert](https://mediamythalert.com/2011/10/06/follow-the-movie-the-famous-made-up-movie-line-crosses-into-the-news/)). Enron (special-purpose entities) and Madoff (feeder funds into a single account) were explained publicly with flow charts of entities and transfers *(general knowledge)*. |
| **ICIJ Panama / Paradise / Pandora Papers graph** | Who owns or controls what, across 11.5 M documents | A graph of officers, entities, intermediaries and addresses (≈ 1 M nodes), explored through Linkurious: typed node icons, typed edges ("officer of", "registered address"), expand-on-click | "With Linkurious … everybody understands how to connect dots." Non-technical reporters found shared addresses and "concentrators" (HSBC behind 2,300+ shells). It won the 2017 Pulitzer. Sources: [Neo4j: How the ICIJ used Neo4j](https://neo4j.com/blog/cypher-and-gql/icij-neo4j-unravel-panama-papers/); [Computer Weekly](https://www.computerweekly.com/news/450280758/Panama-Papers-revealed-by-graph-database-visualisation-software) |
| **Bellingcat MH17 open-source reconstruction** | Where the Buk launcher was, hour by hour, on 17 July 2014 | A route on a map, with **each sighting a geolocated, time-stamped photo or video** and its source and verification method; a timeline that starts "10:45 Departed Donetsk eastbound along H21" | Every point on the line was one verified, cited source. The Joint Investigation Team later matched it. Sources: [Bellingcat: MH17 The Open Source Evidence (2015)](https://www.bellingcat.com/app/uploads/2015/10/MH17-The-Open-Source-Evidence-EN.pdf); [The Buk That Could (2014)](https://www.bellingcat.com/news/2014/07/28/the-buk-that-could-an-open-source-odyssey/) |
| **Fishbone / Ishikawa + 5 Whys** | Why did this happen (root cause) | The problem at the "head"; a spine; category bones (People, Process, Policy, Place / 6M); 5 Whys drills one bone to its root | Breadth (every category considered) plus depth (one chain to the root). The standard method for compliance, HR and operational incidents. Sources: [Wikipedia: Ishikawa diagram](https://en.wikipedia.org/wiki/Ishikawa_diagram); [Fabrico: 5 Whys vs Fishbone](https://www.fabrico.io/blog/5-whys-vs-fishbone/) |
| **Kill chain / event chain** | Which steps had to happen in order, and where the chain could have been broken | A fixed sequence of phases (reconnaissance → … → actions on objectives); each observed event placed in its phase; gaps marked | "Analyze backward" to reconstruct the stages before the first alert. A chain broken at any step fails. Sources: [Lockheed Martin: Gaining the Advantage](https://www.lockheedmartin.com/content/dam/lockheed-martin/rms/documents/cyber/Gaining_the_Advantage_Cyber_Kill_Chain.pdf); [Hutchins, Cloppert, Amin 2011](https://www.researchgate.net/publication/266038451_Intelligence-Driven_Computer_Network_Defense_Informed_by_Analysis_of_Adversary_Campaigns_and_Intrusion_Kill_Chains) |
| **Genealogy tree + Genealogical Proof Standard** | Who is related to whom, and is it proven | Generations as rows; parent → child lines; spouse lines; each relationship cites its sources; conflicts must be resolved and written up | The GPS has five elements: exhaustive research, complete citations, analysis and correlation, **resolution of conflicting evidence**, and a written conclusion. A line on a tree without a citation is not proof. Sources: [BCG Ethics and Standards](https://bcgcertification.org/ethics-standards); [Wikipedia: Genealogical Proof Standard](https://en.wikipedia.org/wiki/Genealogical_Proof_Standard) |
| **Legal chronology and issue tree; Wigmore chart** *(general knowledge)* | What must be proved (elements), what evidence goes to each, and what rebuts it | The claim at the root, legal elements as branches, evidence as leaves with supporting or rebutting marks; a chronology with a cite to the record on each date | It is how litigators prepare a case for trial. Each element must be covered or it fails. Wigmore's 1913 chart is the ancestor of argument mapping. |
| **Compliance / HR case flow** *(general knowledge)* | Has the process been followed (intake → triage → investigation → findings → outcome) | A swimlane or flow diagram, with a decision gate per stage and an owner per lane | Regulators and courts judge the process as much as the finding. |
| **Minard 1869 / Tufte** | The whole story in one picture | Six variables on one plane: the band's **width = army size**, position = route, colour = direction, a temperature line on a time axis below | "May well be the best statistical graphic ever drawn" (Tufte 1983). Lessons: show causality and sequence together, put time on the axis, label directly rather than through a legend, integrate words and picture, and avoid chartjunk. Sources: [Wikipedia: Charles Joseph Minard](https://en.wikipedia.org/wiki/Charles_Joseph_Minard); [Andrew Heiss on Minard](https://www.andrewheiss.com/blog/2017/08/10/exploring-minards-1812-plot-with-ggplot2/) |

### 2.1 What we take from this

1. **Matrix first, chart second (Anacapa).** Links come from records, never from freehand string. This is already the
   app's rule (`CaseMapProjector`). We make that matrix much richer (Part 3 §3).
2. **Line style carries certainty class, and direction carries flow (Anacapa, i2).** Confirmed or recorded links are
   solid. Suggested or unconfirmed links are dashed. Arrows show the flow of money or the instigator of a communication.
3. **Labels on the line (i2, Minard):** an amount, a date, a verb ("paid", "approved", "emailed"). Do not make the
   reader decode a legend.
4. **A time axis under the network (theme lines, Bellingcat, Minard).** Sequence is half the story.
5. **Every mark is a cited source (Bellingcat, GPS).** Hovering any line shows its passage.
6. **Conflicts are shown, not averaged (GPS element 4).** The app's evidence gate already requires this, and the map
   makes it loud: a red ✕ with both sides.
7. **Professions have native shapes:** issue trees (lawyers), money flow (forensic accountants, SIU), claim → source
   (journalists), family trees (genealogists), fishbones (compliance/HR), and link-plus-timeline (investigators).
8. **Non-experts must be able to "connect the dots" (ICIJ).** Plain verbs, icons, and expand-on-click.

---

## Part 3: the design

### 3.0 Principles (from CLAUDE.md and the smart-map rules; not negotiable)

- **Every drawn line has a recorded origin.** Each one is either a stored record naming both ends, a cited passage, a
  person's own link, or a labelled AI proposal that is drawn as *suggested* until accepted. A rule-derived line is
  asserted by `.rule(…)` and its label says "as recorded" or "read from the documents". It is never a finding.
- **Provenance, review, reliability and truth stay separate.** Line width never encodes certainty or guilt (MAP-11,
  `CaseMapVisual`). Width may vary **by link type only**.
- **Never delete.** Removing a line withdraws it (`withdrawLink`, with a reason). Removing an item hides it from a view or
  withdraws its record through its own service. Nothing is destroyed.
- **Works offline.** Everything in §3.3 "rules" runs with AI off. AI steps are optional and go through
  `CaseAIAssistService` (the per-case permission, masking, metering and verifier).
- **Accessible.** Every visual signal also comes as an icon or text. The list stays the equivalent view. Every hover card
  has a keyboard and VoiceOver equivalent. Text follows the system text size. Reduce Motion is honoured.
- **Capability discipline.** No model names anywhere in the new files (they live in Investigate/ and UI/).

### 3.1 Visual grammar

New pure file: **`Kalsmritikosh/Investigate/CaseFile/CaseMapStyle.swift`**. It holds no SwiftUI types except `Color`
tokens kept as names, so it stays unit-testable. Tokens resolve to adaptive system colours in the UI layer
(`Kalsmritikosh/UI/CaseMapPalette.swift`).

#### Nodes

| Kind (`CaseMapNodeKind`) | SF Symbol (keep, or new) | Emoji alternative | Colour token | Shape |
|---|---|---|---|---|
| question (case) | `questionmark.circle.fill` | ❓ | `indigo` | Wide card with a heavier border. It is the story's title card. |
| question (allegation / issue) | `questionmark.circle` | ⚖️ (lawyer), ❓ (others) | `indigo` | Card |
| person | `person.crop.circle` | 👤 | `teal` | **Capsule** (rounded ends), the Anacapa "circle" |
| organisation (new kind `.organisation`, P2) | `building.2` | 🏢 | `teal` | Rectangle with square corners (the Anacapa "box") |
| event | `calendar` | 📅 | `orange` | Card with a date tab on top |
| evidence (document / exhibit / report) | `doc.text` | 📄 | `gray` | Card with a folded corner |
| statement | `quote.bubble` | 💬 | `cyan` | Card |
| hypothesis / lead | `lightbulb` | 💡 | `yellow` | Card with a dashed border (a working idea) |
| contradiction | `exclamationmark.triangle` | ⚠️ | `red` | Card with a notched corner and a ✕ badge |
| action / request | `checklist` | ✅ (done) / 🕒 (open) / ⛔ (blocked) | `blue` | Card; a status bar on the left edge |
| finding | `checkmark.seal` | 🏁 | `green` | Card |
| note | `note.text` | 📝 | `brown` | Dashed card (already the case today) |
| money (record / transaction / account) | `banknote` / `building.columns` (account) | 💸 / 🏦 | `mint` | Card; the amount in large type |
| approval (new kind `.approval`, P1) | `signature` | ✍️ | `purple` | Small card |
| group | `square.stack.3d.up` | 🗂️ | `secondary` | Dashed group card (as today) |

- **Emoji is a per-person choice:** Settings ▸ Map ▸ "Pictures on the map: Symbols / Emoji". The key is
  `caseMap.pictureStyle` in `AppDefaults`. The emoji is drawn with `Text`, which needs no images.
  `CaseMapSpoken.nodeLabel` is unchanged: VoiceOver reads the kind's words, never the emoji.
- **Colour is never alone.** Shape, icon and text all repeat the kind. Each colour token is checked for contrast in light
  and dark at 3:1 against the card fill (`CaseMapPaletteTests`). The card fill becomes a 12 % tint of the kind colour
  over `controlBackgroundColor`, and the border is the kind colour at 60 %.
- **Badges** (top-right of the card, at most two plus a "+n" overflow; each an SF Symbol with words in hover and VoiceOver):
  - unverified source: `circle.dashed` (from `status.kind == .unassessed/.unsupported`)
  - AI-suggested: `sparkles`, violet
  - disputed / in a contradiction: `xmark.octagon`, red
  - needs review: `exclamationmark.bubble` (`review.awaitingReview`)
  - stale / changed since: `arrow.triangle.2.circlepath`
  - pinned: `pin.fill` (exists)
  - restricted: `lock`

#### Links

There are no colours today. Add `CaseMapLinkType.style` in `CaseMapStyle`, which returns a `CaseMapLinkStyle` holding
the colour token, width class, dash, arrowhead kind, mid-marker and verb.

| Relation | Link type(s) | Line | Arrowhead | Mid-marker / label |
|---|---|---|---|---|
| supports | `supports` | solid green, regular | filled triangle → the point | "supports" |
| contradicts / challenges | `challenges` | **red dashed** | filled triangle | **✕ marker** at the midpoint; "challenges" |
| contradiction side | contradiction → doc `derivedFrom` | red dotted | none | "side A", "side B" |
| money | `moneyFrom`, `moneyTo` (drawn as one payer → payee line in money layouts, §3.2) | **thick (type-width "heavy")**, mint | filled triangle in the flow direction | **amount + currency + date**, e.g. "INR 4,50,000 · 12 Mar 2026" |
| communication (new `communicated`, P2) | from the message's participants | dotted, cyan | open arrow, sender → recipient | "emailed · 3 messages" (merged per pair, i2-style) |
| approval (new `approved`, P1) | approval → money record / decision | solid purple | arrow with a **✓ check** marker | "approved by … (role)" |
| task serves question | `requestsEvidenceFor` (work-link `serves`), and the new rule `servesCase` | thin blue, dashed | open arrow → question | "work for" |
| document → point | `derivedFrom` (point → report / doc) | thin grey solid | small arrow → source | "read from" |
| person → organisation (new `memberOf`, P2) | from `CasePersonAttribute.organisation` with a source | solid teal | none | "works for (as recorded)" |
| person ↔ person (ledger relationship, P2) | new `relatedAs` with the ledger `Relationship.Kind` verb | solid teal, thin | as the kind requires (manages →) | the verb |
| belongs to the case (new `partOfCase`, P1) | case → allegation / hypothesis / task without a contract | hairline, secondary | none | hidden unless hovered (structure, not story) |
| time sequence | `occurredBefore` (rule) | **not drawn as lines**. Time is the spine's axis (§3.2). Per-person "threads" join one person's dated events. | small chevrons along the thread | the date at each mark |
| identity | `possibleSamePerson` / `samePersonDecided` | double line (dashed / solid) | none | "same person?" / "same person (decided)" |
| placed in a branch | `placedIn` | not drawn as a line; drawn as a frame enclosure | n/a | n/a |
| AI-suggested (any type) | the proposal's type | **violet dashed overlay** on the type's style, 70 % opacity | the type's arrowhead | `sparkles` + "suggested" |
| withdrawn / rejected | n/a | not drawn (counted in the footer as today) | n/a | n/a |

- **Width classes by type only** (MAP-11 holds): hairline 0.75, regular 1.5, heavy 3.0 (money only), and selected adds
  1.5. Width **never** grows with the amount. A Minard-style "width = amount" is an open question for the owner (§5).
- **Geometry** (new `Kalsmritikosh/Investigate/CaseFile/CaseMapEdgeGeometry.swift`, pure):
  - `clip(from:to:cardA:cardB)` cuts each segment at the two cards' borders (ray–rectangle intersection), so the
    arrowhead sits **on the target card's edge**. This fixes the hidden arrowhead.
  - `parallelOffsets(_ links:)`: n links between the same pair become quadratic curves offset ±12·k, so none overlaps.
  - `labelAnchor(_:)`: the label sits at t = 0.5 on the curve, with a background pill so it reads over lines. When two
    labels would collide, the second moves along the curve (t = 0.35 / 0.65).
  - `hitTest(_ p:, tolerance:)` tests against the sampled curve and replaces the straight-line `CaseMapCanvas.distance`.
- **Labels use text styles** (`.caption2`, `.caption`), resolved through the environment, not a fixed
  `.system(size: 9)`. They therefore follow the app's and the system's text size.
- **Merged links (i2):** two or more links of one type between one pair at `.compact` zoom are drawn as one line with
  "×3". At `.standard` and above each one is shown. Money is never summed across currencies (the existing ARCH-10 rule).
  A merged money line shows "3 payments", and the amounts appear only on hover or in the list.

#### Grouping (frames and lanes)

- **Enclosures** (soft rounded rectangles behind the cards, labelled at the top-left): People & organisations, Money,
  Evidence, Work. Each is drawn from `CaseMapProjection.groups` and the existing `placedIn` frame memberships (frames
  become visible enclosures instead of lines). An enclosure is a visual group; it states nothing.
- **Timeline lane:** a band along the bottom of the Story layout (§3.2).

### 3.2 Layouts that tell the story

New pure file: **`Kalsmritikosh/Investigate/CaseFile/CaseMapStoryLayout.swift`**. It sits beside `CaseMapLayout` and
gives deterministic positions seeded from identity, as today. A story layout is a **view-level arrangement**. It never
moves stored positions without the person's "Arrange" (the existing `arrangeScope` + Undo pattern). Each story layout is
saved as its own frame key (`case_map_layout.frame_key = "story:<layout>"`), so the person's hand layout is never
overwritten.

New `CaseMapViewKind.story` ("Story"), first in the strip, the default when a case opens. Its layout is chosen by
`CaseMapStoryLayout.Kind`:

| Layout | Shape | Default for (`WorkPersona`) |
|---|---|---|
| **storyAtAGlance** (default) | **Top band:** the case question card, centred, with its issues beneath it. **Middle:** a link chart of people/organisations (capsules) on the left, money and accounts in the centre flowing left → right, and documents/evidence on the right. **Bottom:** the **timeline spine**, a horizontal time axis from the earliest to the latest dated item, with event, money, statement and approval marks placed by date (precision-aware: day marks are points, month or year marks are spans, and "as written" undated items sit in an "undated" tray at the right end). Thin vertical "drop lines" tie each dated card in the middle band to its mark on the spine. **Per-person threads** run through the spine. | investigator, siu, compliance, individual |
| **moneyFlow** | Columns by hop: sources (payers that receive nothing) on the left, intermediaries in the middle, final payees on the right; accounts sit with their holders; approvals above the payment they approve | forensicAccountant (and the Money view) |
| **issueTree** | The case question at the root, then allegations/issues, then the evidence for each (supports to the left, challenges to the right, the Wigmore idea), with missing-proof placeholders as **empty dashed slots** ("no evidence recorded for this element yet") | lawyer |
| **claimToSource** | Claims (report points, statements) in a left column, each with an arrow to its source documents in a right column; unverified quotes in amber; a "single-source" badge where `dependence` shows one origin | journalist, researcher, contentCreator |
| **familyTree** | Generations as rows (needs the P8 link types `parentOf` and `spouseOf`); every relationship line cites its source (GPS); conflicting claims are drawn as a red ✕ between alternatives | genealogist |
| **fishbone** | The case question at the head; bones = People, Process, Policy, Place/Systems; findings, hypotheses and contradictions are placed on bones only by the person (or as AI suggestions). There is no automatic causal placement, because a cause is a finding (see `CaseMapLinkType.Family`: "there is deliberately no 'caused' type"). | compliance (optional) |
| **chronology** | The spine alone, full height, one lane per person (theme lines) | the Chronology view |

The defaults come from `CaseMapStoryLayout.defaultKind(for: WorkPersona?)` in `Kalsmritikosh/UI/ShellWords.swift`'s
neighbourhood. The layout picker in the view strip uses each profession's words: "Story", "Money trail", "Issues and
proof", "Claims and sources", "Family tree", "Why it happened", "Timeline".

Spine details (`CaseMapStoryLayout.spine(_ p:, width:)`):
- The time scale is linear, and switches to a compressed scale when gaps are more than 10× the median gap. A gap is
  drawn as a "≈ 2 years" break mark, so a single outlier does not squash the story.
- A mark's precision comes from `CaseMapNode.timeValue` (`CaseTimeValue`): a day is a dot, a month a short bar, a range
  a bar from start to end, and "approximately" an open-ended fuzzy bar. Nothing is ever shown more precisely than it
  was recorded (TIME-02).
- Days are bucketed in each node's recorded zone (`dateTimeZone`, the money "UTC" day fix from deep dive batch 3).

### 3.3 Automatic drawing: "Draw the story"

There is one button in the map toolbar: **"Draw the story"** (`wand.and.stars`). In each persona's words it is "Draw
the matter's story", "Draw the story's trail" or "Draw my file". It runs two passes and always reports what it did.

#### Pass A: rules (always available, AI off, offline)

Rules are pure projection code in a new file, **`Kalsmritikosh/Investigate/CaseFile/CaseMapStoryRules.swift`**, called
from `CaseMapProjector.project` after the existing sections. They produce **projection links** (nothing is written),
asserted by `.rule(...)`, and each carries its origin and source:

| Rule | Input (already recorded) | Link | Phase |
|---|---|---|---|
| R1 belongs-to-case | every allegation and hypothesis of the case | `partOfCase` case → allegation/hypothesis | P1 |
| R2 case work | every task with no contract and no work link | `partOfCase` case → task ("work of this case, no question named yet") | P1 |
| R3 approvals | `CaseApproval` (active) | node `.approval`; `approved` approval → money record (`moneyRecordID`), with source = the approval's `sourceVersionID`/`blockID`/`quote` | P1 |
| R4 approver is a case person | an approval whose approver **exactly matches** a case person row's name | **not a link.** It becomes a `possibleSamePerson`-style *suggestion* ("approver named X; case person X?", pending review), because a name alone is never the same person | P1 |
| R5 person → document mentions | ledger entity mentions in case documents, for case persons with `entityID` | `mentions` doc → person, source = the mention's passage (block/quote) | P2 |
| R6 person → event | `event_entities` for events whose `source_object_id` is a case document | `attributedTo`-family new type `involvedIn` person → event; the event node is a **ledger event read from the documents** (`.rule("dated events read from the documents")`, status "Read from the document — not checked") | P2 |
| R7 communication | `email_participant_occurrences` for case messages: sender entity → each recipient entity | `communicated` person → person, merged per ordered pair; origins = the message objects; source = the message (header) | P2 |
| R8 ledger relationships | `relationships` rows with `source_object_id` in case documents and both ends mapped to case persons | `relatedAs(kind)` with the kind's verb | P2 |
| R9 organisation | `CasePersonAttribute` `.organisation` with origin `.source` | `memberOf` person → organisation node (one per normalised value, record kind `personAttribute`) | P2 |
| R10 person threads | dated nodes linked to a person (statements, events, money, approvals) | not links: a **thread** drawn on the spine in date order | P6 |

Entities that are not case persons are **not** turned into person nodes automatically. The footer counts them: "14 other
names in the documents are not people of this case — Review names". The existing `CaseMapPeopleTools` add-person flow
opens a pre-filled list. This keeps "same name ≠ same person" and stops the map exploding.

All rule links show **"Read from the records — a hint, not a finding"** (`AIFindingLabels.hint`), and in hover, the
rule's name and its origin.

#### Pass B: AI (only on AI plans, under the case's AI permission)

- It uses the **existing** `CaseAIAssistService.run(caseID:task:actor:)` with `CaseAITaskKind.links` (and `.organize`
  for frames), focused on the case question and the unlinked items (`CaseAIAssistTask.focus = unlinked keys`). No new
  model path, prompt or provider is added. Reading the whole case goes through `CaseReader` / `CaseWholeReading` as now.
- Results are `CaseAIProposal` rows (kind `.link`, payload type/from/to/reason, `citations` verified by the case
  verifier, `grounding` cited or hypothesis).
- **On the map** (new `CaseMapInput.proposals: [CaseAIProposal]`, a new `CaseMapPart.aiProposals`): each pending
  `.link` proposal is projected as a `CaseMapLink` with `assertedBy: .model(...)`, `review: .pendingReview`, status
  "Suggested by the AI — not a decision", and **sources = its verified citations** (`CaseMapSourceRef` from
  `CaseAICitation`). It is drawn in the violet dashed "suggested" style with `sparkles`. A proposal with
  `grounding == .hypothesis` (no verified passage) is drawn **only when the person turns on "Show unsupported
  suggestions"**, and is labelled "Model hypothesis — no passage verified".
- **Accept / Correct / Reject** on the line's hover card, in the inspector, and in the list's context menu, wired to the
  existing `accept(caseID:proposalID:editedText:actor:)` and the reject/defer calls. Correct opens the link editor
  (§3.4) pre-filled, and records the proposal as `edited`. Accepting writes the investigator link **with its citations**
  (P4 adds source columns to `case_map_links`, and `apply` passes the citations), so the accepted line keeps its passage.
- A rejected or deferred unchanged proposal is not proposed again (the existing AI-09 memory).

#### What the person sees after "Draw the story"

A sheet, "What was drawn":
- "From your records: 12 lines (5 belong-to-case, 3 approvals, 4 people in documents)."
- "Suggested by the AI: 6 lines waiting for you (4 cite a passage, 2 do not). Review them one by one ▸"
- "Not drawn: 14 names are not people of this case (Review names ▸); 3 documents could not be read."
- If AI is off: "AI is off — only lines your records prove were drawn" (`OfflineSearchResults`-style honest wording).

After the sheet, the canvas animates the new lines in (§3.6), and switches to the Story layout if the person had none.

"Review them one by one" steps through suggestions: it centres each line, shows its hover card pinned open, and offers
Accept, Correct, Reject or Later with ⌘↩, ⌘E, ⌫ and Space. It is modelled on the existing review flows.

### 3.4 Manual editing

Every manual action writes through an existing service and repository (`CaseMapRepository`, `CaseFileService`,
`CasePeopleModel` service). There are no map-only records.

- **Add an object:** a "+" palette in the toolbar (Person, Organisation, Event, Note, Question, Action, Money record,
  Approval). Each opens the existing add form of its owning record (add person, add chronology entry, add allegation,
  create task, record money, record approval) and places the new node where the person clicked
  (`CaseMapWorkspaceModel.move` after the reload).
- **Draw a link by dragging:** each card, when hovered or selected, shows a small **link handle** (a circle at its right
  edge, `link.circle`). Dragging from it draws a rubber-band line. Dropping on another card opens the **link editor**
  popover:
  - Kind: a picker of `CaseMapLinkType.drawable` types plus the new drawable types (`approved`, `communicated`,
    `memberOf`, `relatedAs`, `parentOf`, `spouseOf`, `involvedIn`), shown with each type's line sample and plain verb.
    It offers only types valid for the two kinds (`CaseMapLinkRules.allowed(from:to:)`, a new pure table).
  - Label (optional, ≤ 80 characters), certainty (the existing `CaseMapCertainty`), and when it holds (`CaseMapValidity`).
  - **Source:** "Where is this said?" A passage picker that searches the case (`CaseRecordSearch`), or "None — my own
    judgement". A link without a source is saved with the note style (dotted, "Your link — no source cited") and never
    counts as documentary support.
  - Rationale (required, as today).
  - Keyboard path: select A, press L ("Link to another item…", which exists), choose B from a searchable list, and the
    same editor opens.
- **Move:** drag (exists). **Pin** (exists). **Group:** select several (⌘-click, exists), then "Put in a frame…", which
  uses `placeInFrame` (exists) and draws an enclosure.
- **Delete → Withdraw.** "Withdraw link…" asks for a reason and calls `withdrawLink` (exists). "Hide from this view"
  exists. A record is withdrawn only through its own service where it has one (e.g. person attributes, money records);
  otherwise it is hidden. Copy never says "delete".
- **Undo:** the existing `Undo` (footer) covers move, arrange and pin. P4 extends it to link create (undo = withdraw with
  the reason "Undone") and link edit (a new revision via `revisesLinkID`, so undo withdraws the revision and restores the
  previous one).
- **Correcting an automatic (rule) line:** rule lines are not records and cannot be withdrawn. "This is wrong…" on a rule
  line records an investigator **counter-link** of type `challenges`. Better, P4 adds `case_map_link_dismissals`
  (case, link id, reason, by, at, never deleted) so a dismissed rule line is drawn hidden-with-count ("2 automatic lines
  you dismissed"). The record it came from is unchanged, and the person is told where to correct the record itself
  ("Edit the approval ▸").

### 3.5 Hover

A new pure builder, **`Kalsmritikosh/Investigate/CaseFile/CaseMapHoverCard.swift`**:
`static func node(_ n: CaseMapNode, in p: CaseMapProjection) -> CaseMapHoverCard` and
`static func link(_ l: CaseMapLink, in p: CaseMapProjection) -> CaseMapHoverCard`. Each returns plain lines, so it is
unit-testable and is also the VoiceOver custom content.

**Node card:** icon, kind and title; the recorded status in words; review state; date at its precision
(`dateLabel`); amount (`money.display`); "N sources", the first source as "Document name, p. 4 — “quote…”" (page via
`CaseCitationText`); who recorded it and when (`author.label`, `recordedAt`); badges spelled out; its link counts by
family ("3 evidence · 2 money · 1 work"); and one hint line: "Click to open · drag the ○ to link".

**Link card:** "A —verb→ B" in plain words; type label; `basis`; every source with its page and quote (first 2, then
"+n more"); `assertedBy.label` (Recorded by Ada / Hint from the records — approvals rule / AI — not a decision); review
state; certainty and validity; recorded date. For a suggestion: Accept, Correct, Reject.

**Mechanics** (`CaseMapCanvas`):
- `.onContinuousHover(coordinateSpace: .local)` sets `hovered: CaseMapWorkspaceModel.Selection?` after a 300 ms dwell,
  using `CaseMapLayout.hit` for nodes and `CaseMapEdgeGeometry.hitTest` for links.
- An overlay card (not a popover, so focus is never stolen) sits 12 pt from the pointer, flipping at the edges, with
  `.regularMaterial` and max width 320. It hides on pointer exit, on pan or zoom, or on Escape.
- **Visual hover effect:** the hovered node grows its border to 2 pt in its kind colour, its links brighten to full
  opacity, and every unrelated node and link dims to 35 % ("focus by dimming"). With Reduce Motion the change is
  instant; otherwise a 0.15 s ease.
- **Keyboard:** the selected item plus Space shows the same card pinned ("Quick look"). Arrow keys move selection to
  the nearest card in that direction (new `CaseMapLayout.neighbour(of:direction:)`). Tab walks the list order.
- **VoiceOver:** the canvas's accessibility children (exist) get `.accessibilityCustomContent` from the same card
  lines, plus actions "Show links", "Accept suggestion" and "Reject suggestion" where they apply.

### 3.6 Animation (purposeful, subtle, honours Reduce Motion)

All motion lives in a **separate top layer**: a second `Canvas` inside `TimelineView(.animation(minimumInterval: 1/30,
paused: !motionActive))`. The static map (cards, lines, labels) is not redrawn every frame. A new pure
`Kalsmritikosh/Investigate/CaseFile/CaseMapMotionPlan.swift` decides what moves:

| Motion | What | Rule |
|---|---|---|
| **Draw-in** | New lines (since the person last looked, or just drawn by "Draw the story") stroke from source to target over 0.6 s; new cards fade and scale from 0.9 | Only items in `CaseMapChangesPanel`'s "new" set, or just drawn; once per item per session |
| **Money flow particles** | 3 small dots per visible money line travel payer → payee, 4 s per loop | At most 60 money lines animated (the nearest to the centre); paused when the window is not key or the map is panning |
| **Contradiction pulse** | The ✕ marker and the contradiction card's border pulse (opacity 0.6 ↔ 1) every 2 s | Only unreviewed or reopened contradictions; it stops once reviewed |
| **Suggested shimmer** | A slow dash-phase drift on violet suggested lines (they "aren't settled") | Only pending AI suggestions |
| **Hover** | Dimming and brightening (§3.5) | 0.15 s |
| **Replay the story** | A ▶ "Replay" button on the spine: a playhead moves through time in date order. Items appear when their date is reached; lines draw when both ends exist; money particles run on each payment as it happens; the playhead stops briefly at contradictions and approvals. A speed control (1× / 2× / 4×) and a scrubber are provided. The past-checkpoint rule from the map-first plan applies: at time *t* only items dated ≤ *t* show, and undated items show at the end. | Deterministic order: `eventDate`, then identity |

**Reduce Motion** (`@Environment(\.accessibilityReduceMotion)`, already read in `CaseMapWorkspaceView`): no
particles, no pulse, no shimmer, no draw-in. Money direction is still shown by arrowheads. A contradiction shows a static
✕ plus a "Needs review" badge. Replay becomes a **step-through**: Next and Previous buttons move the playhead from event
to event with an instant highlight. `CaseMapMotionPlan.plan(reduceMotion: true)` returns no continuous animations, which
a unit test asserts. **Reduce Transparency:** the hover card uses an opaque background.

### 3.7 Performance for large cases

What exists: `CaseMapLayout.cull` (visible rect, `drawCap = 400`), semantic zoom (`CaseMapZoomDetail`), folds, collapsed
groups, list paging, and `CaseMapPerfHarnessTests` (≈ 55 k items load in ≈ 6 s).

What is added:
- **Link cap and priority:** at most 1,500 link segments drawn (`CaseMapCanvas.linkDrawCap`), prioritised as selected or
  hovered first, then contradictions, money, suggestions, evidence, work, structure. The footer says how many were held
  back, matching the node cap message.
- **Level of detail for links:** at `.outline` zoom draw only aggregated **group-to-group bundles** (one line between two
  collapsed groups or enclosures with "×n"). At `.compact` there are no labels and merged parallels. At `.standard` and
  above there are labels and arrowheads.
- **Clustering:** when more than 400 items are in view, cards of the same kind within one enclosure cluster into a
  "people ×37" bubble that expands on click, reusing `CaseMapGroup` and `toggleCollapse`.
- **Geometry cache:** `CaseMapEdgeGeometry` results are cached per (link id, endpoint positions) in
  `CaseMapWorkspaceModel` and invalidated on move. Hit testing uses a uniform grid index over curve bounding boxes
  (`CaseMapEdgeIndex`).
- **Motion budget:** the motion layer animates at most 60 money lines, 20 pulses and 40 draw-ins at a time, and pauses
  off-key or while panning.
- **Ledger reads (P2):** the new reads are bounded by the case's document object ids (already bounded by custody) and
  paged (`LIMIT/OFFSET`, 5,000 rows a page). Counts beyond a cap are stated ("first 5,000 mentions shown; 2,140 more in
  the list").
- **Budgets** added to `CaseMapPerfHarnessTests`: projection with story rules ≤ 1.25× today's at 50 k items; first paint
  of the Story layout at 2,000 items ≤ 500 ms; hover hit-test ≤ 2 ms at 1,500 links; motion layer ≤ 4 ms per frame at
  60 money lines.

---

## Part 4: phased build plan

Each phase is one agent session: build, the targeted suites, `ci/guards/run-all.sh`, the grep guard
(Kalsmritikosh-prefixed), one commit. Off-screen pictures are written by the render suites and copied to
`docs/evidence/map-story-2026-12-xx/`. Per the three-tier rule, each phase runs every suite that touches the changed
type (grep the tests for `CaseMapLinkType`, `CaseMapNodeKind`, `CaseMapCanvas` and so on).

### P1: draw what the records already prove, with icons and line styles (the most visible fix)

**Scope**
- `CaseMapProjection.swift`:
  - Add `CaseMapLinkType.partOfCase` (family `.arrangement`, not drawable, stroke dotted) and `.approved` (family
    `.work`, directed, solid, **not** drawable until P4).
  - Add `CaseMapNodeKind.approval` and `CaseMapRecordKind.approval`.
  - Call `CaseMapStoryRules.apply(&nodes, &links, input:)` (rules R1–R4) before groups are made.
- `CaseMapInput.approvals: [CaseApproval]` (with `CaseMapPart.money` covering the read); `CaseMapService` passes the
  case's approvals (already read for the money ledger; `CaseApprovals` repository).
- New `CaseMapStoryRules.swift` (R1, R2, R3; R4 as `possibleSamePerson`-style pending suggestions between an approval
  and a case person, labelled "same name only").
- New `CaseMapStyle.swift` (node colour, shape, emoji; link colour, width class, arrowhead, marker, verb) and
  `UI/CaseMapPalette.swift`.
- New `CaseMapEdgeGeometry.swift` (clip to card border, parallel offsets, label anchor, curve hit test).
- `CaseMapCanvas.draw`: kind-tinted cards and shapes, filled arrowheads on the card edge, coloured and typed lines, the
  ✕ marker on `challenges` and contradiction sides, ✓ on `approved`, money amount labels, label pills in text styles,
  badges. `tap` uses the curve hit test.
- `CaseMapLegend`: a line sample and node sample per kind, generated from `CaseMapStyle`.
- Settings ▸ Map: "Pictures on the map: Symbols / Emoji".
- `CaseMapVisual.lineWidth` gains its width class by type (MAP-11 comment updated: by type only, never certainty or
  amount).

**Acceptance checks**
1. The walked matter (one question, A1, five template tasks, no documents) shows **6 lines**: case → A1, and case → each
   of the five tasks. Their hover/list text reads "Belongs to this matter — from the case file".
2. A case with a money record and an active approval shows an approval card joined by a purple ✓ line to the payment.
   The line's source is the approval's passage.
3. An approver whose name equals a case person's name is **not** linked. It shows as a pending "same name only"
   suggestion.
4. Arrowheads are visible on horizontal, vertical and diagonal links, and lie on the target card's border.
5. Two links between the same pair do not overlap.
6. No line is drawn without an origin (an invariant test over every link of `CaseMapProjector.project`).

**Tests**
- `KalsmritikoshTests/CaseMapStoryRulesTests.swift`: R1–R4, including determinism (same records in any order give the
  same link ids), withdrawn approvals produce no line, and the walked-matter fixture yields exactly 6 links.
- `CaseMapEdgeGeometryTests.swift`: clipping on 8 directions, parallel offsets, curve hit test.
- `CaseMapStyleTests.swift`: every `CaseMapNodeKind` and `CaseMapLinkType` has a style, symbol, verb and emoji; colours
  are never the only difference (shape or icon differ per kind); width by type only.
- `CaseMapPaletteTests.swift`: contrast ≥ 3:1 light and dark.
- Update `CaseMapTests`, `SmartMapContractsTests` and `CaseMapAccessibilityTests` for the new kinds and link counts.
- Render: `CaseScreensRenderTests` adds `map-story-p1-walked-matter.png` and `map-story-p1-money-approval.png`. Each must
  have ink, **non-grey pixels**, and at least N line pixels between card centres (a pixel probe along the segment).
- `PersonaWalkCaseTests`: the map shows lines for the lawyer walk's matter.

### P2: people, organisations and communication from the documents (ledger-derived lines)

**Scope**
- New read-only repository method `CaseMapLedgerReader` (in `Storage/Repositories/CaseMapLedgerRepository.swift`, raw
  sqlite3 style), with input = the case's document object ids. It reads entity mentions (passage block and quote),
  `event_entities` plus `events`, `relationships`, and `email_participant_occurrences`. Results are paged.
- `CaseMapInput.ledger: CaseMapLedgerFacts` and `CaseMapPart.ledgerLinks` (a failed read is a part not loaded, never
  "no links").
- Rules R5–R9. New link types: `involvedIn`, `communicated`, `relatedAs` (carrying `Relationship.Kind` as a verb),
  `memberOf`. New node kind `.organisation`, with record kind `personAttribute` for R9.
- Ledger events become event nodes (record kind `ledgerEvent`) only when they involve a case person. They are labelled
  "Read from the document — not checked" (`.rule`).
- Footer: "N other names in the documents are not people of this case — Review names ▸" (opens `CaseMapPeopleTools`).

**Acceptance checks**
1. An email between two case persons shows a cyan dotted arrow sender → recipient, "emailed · n".
2. A case person mentioned in a document has a "mentioned in" line with the passage in hover.
3. Entities that are not case persons produce no nodes, only the count.
4. A ledger read failure shows the partial-load banner naming "people in the documents".

**Tests:** `CaseMapLedgerRulesTests` (pure, on facts), `CaseMapLedgerRepositoryTests` (temporary ledger),
`CaseMapPerfHarnessTests` (projection budget with 50 k mentions), render `map-story-p2-people.png`.

### P3: hover cards, focus-by-dimming, keyboard and VoiceOver equivalents

**Scope:** `CaseMapHoverCard.swift` (pure); the canvas's `onContinuousHover`; the overlay card; dimming;
Space = Quick look; arrow-key neighbour navigation (`CaseMapLayout.neighbour`); `accessibilityCustomContent` from card
lines.

**Acceptance:** hovering a node or a link shows the card within 300 ms with kind, summary, sources with page, status,
who and when. Escape hides it. Space shows the same card for the selection. VoiceOver reads the same lines.

**Tests:** `CaseMapHoverCardTests` (lines per kind and type, page text, "Hint" or "AI" wording, no emoji in spoken
text), `CaseMapAccessibilityTests` (custom content present), render `map-story-p3-hover.png` (hover state forced by a
debug-only init parameter, added to the no-debug-boot-args gate if it is a launch argument).

### P4: draw, edit, withdraw and undo links by hand, with a source

**Scope**
- Migration **v229**, inside a SAVEPOINT. It rebuilds `case_map_links` to widen the `link_type` CHECK (adding the new
  drawable types) and adds `source_version_id`, `object_id`, `block_id` and `quote` (nullable). It keeps the
  `case_map_links_fixed` trigger. It adds `case_map_link_dismissals` (append-only, with a reason).
- Follow the schema-bump rules: update `latestVersion`, `MigrationMatrixTests`, the self-heal sentinel list, and the
  audit-chain notes if the table is chained.
- `CaseMapRepository.addLink` gains `source: CaseMapSourceRef?`. The projection gives investigator links their source.
- `CaseAIAssist.apply` passes the proposal's verified citation as the link's source.
- The link handle drag, the link editor popover, the `CaseMapLinkRules.allowed` table, "Withdraw link…", "This
  automatic line is wrong…" (dismissal), and Undo for create and edit.

**Acceptance:** drag A → B, choose "approved", pick a passage, then save. The line shows with the passage in hover.
Undo withdraws it with the reason "Undone", and it is still in the ledger (counted as withdrawn). A dismissed rule line
is hidden and counted, and the underlying record is unchanged.

**Tests:** `MigrationMatrixTests` (v229), `CaseMapRepositoryTests` (source round trip, CHECK accepts the new types and
refuses unknown ones, withdraw never deletes), `CaseMapLinkRulesTests`, `CaseMapUndoTests`, the `SmartMapS10Tests`
accept path keeps citations.

### P5: "Draw the story" (rules + AI suggestions shown on the map)

**Scope:** the toolbar button; `CaseMapInput.proposals` and `CaseMapPart.aiProposals` (read via
`CaseAIAssistService.proposals(caseID:)`); projecting pending `.link` proposals as suggested links with citation
sources; the "What was drawn" sheet; one-by-one review (Accept / Correct / Reject / Later); the "Show unsupported
suggestions" toggle. AI runs only on the person's press, under the case's permission. With AI off, the sheet says only
rule lines were drawn.

**Acceptance:** with AI off, the button draws rule lines and states that AI is off. With a stubbed reader (test), the
proposals appear violet and dashed with a sparkle. Accept turns the line solid in its type colour with the same
passage. Reject removes it from view, and it is not proposed again unchanged.

**Tests:** `CaseMapDrawStoryTests` (stub reader, through the existing `CaseAIAssist` injection used by
`SmartMapS10Tests`), the grep guard (no model names in the new files), render `map-story-p5-suggested.png`.

### P6: story layouts and the timeline spine

**Scope:** `CaseMapStoryLayout.swift` (storyAtAGlance, moneyFlow, issueTree, claimToSource, chronology; fishbone
placement slots), `CaseMapViewKind.story` as the default view, the layout picker with persona words,
`defaultKind(for:)`, the spine (precision-aware marks, gap breaks, undated tray), drop lines, per-person threads (R10),
and enclosures for groups. Positions are saved under the `story:<layout>` frame keys and never overwrite the hand layout.

**Acceptance:** for the Vantage-Quay-style fixture, Story shows the question on top, people on the left, money flowing
left → right, documents on the right, and a dated spine at the bottom where every dated item has a mark at its
precision. The money flow puts pure payers left of payees. Each of the nine personas opens on its own default layout.

**Tests:** `CaseMapStoryLayoutTests` (determinism, no overlaps, column order, spine monotonic in date, day vs month marks,
the UTC money-day rule), `PersonaWalkCaseTests` (default per persona), render one picture per layout
(`map-story-p6-<layout>.png`).

### P7: animation and "Replay the story"

**Scope:** `CaseMapMotionPlan.swift` (pure); the motion `Canvas` layer in a `TimelineView`; draw-in, money particles,
contradiction pulse, suggestion shimmer; Replay (play, pause, speed, scrubber) applying the past-checkpoint rule; the
Reduce Motion step-through.

**Acceptance:** with Reduce Motion off, money particles move payer → payee and new lines draw in once. With Reduce Motion
on, nothing moves continuously, and Replay offers Next and Previous. At replay time *t* no item dated after *t* is shown.

**Tests:** `CaseMapMotionPlanTests` (no continuous motion under Reduce Motion; budgets 60/20/40; replay order and the
past-checkpoint rule), the perf frame budget in `CaseMapPerfHarnessTests`, and a render of replay at the midpoint.

### P8: scale, clustering, and profession extras

**Scope:** link cap and priority, group-to-group bundles at outline zoom, kind clustering, the geometry cache and grid
index. Also new drawable types `parentOf` and `spouseOf` (a v230 CHECK widening), the familyTree layout with GPS wording
("every relationship cites its source; conflicts are shown, not resolved by the app"), and fishbone slots placed by the
person.

**Acceptance:** at 50 k items the canvas stays within budget, and the footer states held-back lines. The genealogist's
family tree draws parent → child rows with sources in hover.

**Tests:** `CaseMapPerfHarnessTests`, `CaseMapClusterTests`, `CaseMapFamilyTreeTests`, render `map-story-p8-family.png`.

### P9: help, legend, docs and the GUI walk

**Scope:** `HelpRegistry` entries ("Lines on the map", "Draw the story", "Replay"); `USER_MANUAL` / `BEGINNER_GUIDE`
regenerated; `SMART_MAP_COMPLETION_MATRIX` rows added (MAP-STORY-01…); the GUI walk routes for hover, drag-to-link,
Draw the story and Replay (`scripts/gui-walk-routes.sh`); and replacing the "43 records in 9 stores" footer wording
with "43 administrative records (work log, contact log…) are listed under Coverage, not drawn".

**Acceptance:** a walk on the Debug build shows lines on the walked matter, hover cards, a drawn link and replay. The
evidence is in `docs/evidence/gui-walk-…`.

---

## Part 5: open questions for the owner

1. **Width = amount on money lines (Minard).** The current rule MAP-11 forbids width encoding anything but type. Allow a
   "Width shows amount" switch in the Money trail layout only, within one currency? (Recommended: off by default, with
   the switch available.)
2. **Emoji default:** Symbols (recommended for professional personas) or Emoji (perhaps for "Someone sorting out their
   own matter")?
3. **Story as the default view** for every case, or only once a case holds documents?
4. **"Draw the story" on new documents:** should the rules pass run automatically after Auto-fill (no AI, no send), so
   lines appear without a press? (Recommended: yes for rules; AI always on press.)
5. **Names in documents that are not case people:** keep them as a count with "Review names" (recommended), or show them
   as faint unconfirmed person nodes?

## Owner decisions (2026-12-09)

1. **Money lines:** thickness shows the amount (bigger payment = thicker line), and the exact amount is also written on the line.
   This replaces the earlier rule that thickness only shows the link's kind, for money links only.
2. **Pictures:** Apple symbols by default; emoji available as a setting.
3. **Default view:** the story view opens first (question on top, people, money left→right, documents, timeline at the bottom),
   with each profession's own best layout.
4. **Names found in documents that are not case people:** faded dashed cards marked "found in documents", accepted into the
   case with one click.
5. **Rules pass after Auto-fill:** yes (agent default; the owner may change it) — the deterministic "Draw the story" pass runs
   after Auto-fill and after documents are added.
