# Kalsmritikosh · Professional workspace redesign

10 December 2026 · Implementation brief for product, design, engineering and QA

## Product decision

Keep one evidence engine and give each file a professional work context. On opening the file, the person should recognise what is being worked on, what is waiting, who owns the next decision and what document must leave the office. Use the current persona picker as a default for new files. Store the assignment type and chosen terminology with the file so reopening a solicitor’s matter after using a journalist profile gives it back its own language. Use a neutral default where jurisdiction or office procedure is unknown.

This static review covers the 63 named root destinations, 168 jobs across the nine active persona packages and 60 entries in the generated module inventory on `investigations-next` at `1f20351043de73e8e1b8e4fe7e8d232219f4adee`. It samples onboarding, the shell, job routing, forms, evidence controls, help and the Smart Map. It does not establish every rendered string, every modal, permission enforcement by a multi-user service, or end-to-end behaviour on a signed Mac build. The companion CSV reconciles each proposed job label to its stable ID. Sequence numbers there are a reading order. The branches and handoffs below govern execution. These English labels are proposed UI copy. Sources document professional concepts in particular settings. Local names and procedural rules require validation with the intended office.

## What already exists and what should change

| Inspected surface | Evidence at this revision | Engineering decision |
|---|---|---|
| Home, sidebar and case headings | ShellWords already supplies Matters, Stories, Projects, Claims, Engagements, Research cases and My files, plus role-aware search and map labels. It has a single report-intake flag and defaults for other destinations. | Extend the existing vocabulary at its callers. Use per-workflow choices for intake, priority and due dates. Keep role titles that work. [ShellWords](https://github.com/sasmalgiri/kalsmritikosh/blob/1f20351043de73e8e1b8e4fe7e8d232219f4adee/Kalsmritikosh/UI/ShellWords.swift) |
| More tools, shortcuts and menus | Plain names already include Result tables for DataLab. Root titles, palette blurbs, shortcut help and accessibility labels use multiple paths. The work blurb still names five roles. | Resolve a title, action and description for the active context once. Use them in lists, window title, menu, accessibility and Help. Index legacy aliases for discovery. [Root navigation](https://github.com/sasmalgiri/kalsmritikosh/blob/1f20351043de73e8e1b8e4fe7e8d232219f4adee/Kalsmritikosh/UI/RootView.swift) |
| Onboarding | Profession, folder access, device capabilities and a Project Delta example are already present. | After choosing the role, start with an assignment or resume a real file. Offer sample files with the nine role-specific scenarios below. Let people choose individual documents at intake. [Onboarding](https://github.com/sasmalgiri/kalsmritikosh/blob/1f20351043de73e8e1b8e4fe7e8d232219f4adee/Kalsmritikosh/UI/OnboardingView.swift) |
| Professional Jobs | The view already supports per-file work, pending decisions, non-applicable reasons, scoped documents and guided workflows. Its five generic phases are assigned by job kind. | Select steps and dependencies by assignment type. A correction follows publication and a recovery check follows a recovery action, even when the generic kind sorts earlier. [Job UI](https://github.com/sasmalgiri/kalsmritikosh/blob/1f20351043de73e8e1b8e4fe7e8d232219f4adee/Kalsmritikosh/UI/PersonaJobsView.swift) |
| Job execution | The workflow runner wraps the direct executor where configured. The direct DataLab branch returns eligible source versions. A list of eligible inputs alone cannot satisfy a tracing-schedule workflow. | Trace each normal button to its persisted work product. Open, resume or prefill the existing editor when available. Credit completion only when the task-specific output exists. [Service](https://github.com/sasmalgiri/kalsmritikosh/blob/1f20351043de73e8e1b8e4fe7e8d232219f4adee/Kalsmritikosh/Personas/PersonaJobService.swift) · [Runner](https://github.com/sasmalgiri/kalsmritikosh/blob/1f20351043de73e8e1b8e4fe7e8d232219f4adee/Kalsmritikosh/Personas/PersonaJobWorkflowRunner.swift) |
| Registers and evidence requests | The manual already describes requesting expected items, linking received documents, duplicate handling, partial returns and in-place contradiction review. | Link these records from each professional workspace. A line of enquiry can have multiple requests, an interview and a documented decision. [Manual](https://github.com/sasmalgiri/kalsmritikosh/blob/1f20351043de73e8e1b8e4fe7e8d232219f4adee/docs/USER_MANUAL.md) |
| Drafting and release | The studio shell and case controls already support case prefill, provenance and human-entered fields. | Present role-specific drafts and release criteria. Keep export checks. Distinguish a reviewed draft, actual external delivery and a recorded external decision. [Studios](https://github.com/sasmalgiri/kalsmritikosh/blob/1f20351043de73e8e1b8e4fe7e8d232219f4adee/Kalsmritikosh/UI/PersonaStudioShell.swift) · [Case controls](https://github.com/sasmalgiri/kalsmritikosh/blob/1f20351043de73e8e1b8e4fe7e8d232219f4adee/Kalsmritikosh/UI/StudioCaseControls.swift) |
| Map and help | Map story UI, a generated readiness matrix and a searchable help registry exist. Verification varies by row. | Use the existing graph as an optional view of the same work records. Update the help registry and recorded UI walks with each vertical slice. [Map evidence](https://github.com/sasmalgiri/kalsmritikosh/blob/1f20351043de73e8e1b8e4fe7e8d232219f4adee/docs/SMART_MAP_RELEASE_READINESS.md) · [Help](https://github.com/sasmalgiri/kalsmritikosh/blob/1f20351043de73e8e1b8e4fe7e8d232219f4adee/Kalsmritikosh/UI/Help/HelpRegistry.swift) |

## Nine working environments

### 1. Investigator

**Landing page:** Investigation plan. Internal investigation by default. Offer policing language only after explicit selection of a policing context. A UK example uses “line of enquiry”. An internal team can choose “investigative lead”.

| UI element | Proposed behaviour |
|---|---|
| Primary sections | Open enquiries · Exhibits · Interviews · Chronology · Decisions · Report |
| Primary action | Open a line of enquiry |
| Fields shown in the working record | Question, why it matters, competing account, source or witness sought, assignee, due date, returns, outstanding questions, decision and reasons. |
| Order and decision points | Record a concern → agree remit → secure material at risk → open and assign enquiries → review returns → record findings → hand over. A new contradiction reopens the relevant enquiry. Remediation applies to the internal incident route. |
| End-to-end acceptance case | A witness disputes an invoice date. Open an enquiry from the contradictory passages, request the original, attach the reply, update the chronology and submit a reasoned disposition. Closing the enquiry preserves the earlier account. The exhibit schedule retains a row-level link to the invoice. |

[Professional reference](https://www.college.police.uk/guidance/conducting-effective-investigations/understanding-process-your-role-and-obligations)

### 2. Lawyer / litigation support

**Landing page:** Matter file. Choose litigation, contract review or advice at intake. Choose jurisdiction and client protocol before exposing procedure-specific terms such as deposition, disclosure or discovery.

| UI element | Proposed behaviour |
|---|---|
| Primary sections | Issues · Chronology · Document review · Witnesses · Production sets · Key dates |
| Primary action | Open a matter |
| Fields shown in the working record | Client instructions, forum, party, issue, custodian, document family, responsiveness code, privilege candidate, counsel decision, redaction check, production identifier. |
| Order and decision points | Receive instructions → identify issues and dates → preserve and collect → review and code → resolve privilege and redactions → approve release. A new custodian sends work back to collection. Contract matters can finish with advice and an obligations schedule. |
| End-to-end acceptance case | Prepare one production set containing an email family. Counsel withholds one candidate and approves a redacted attachment. Reopen the exported package and verify correct contents, log and review decision. A paralegal recording an external approval must identify its source. |

[Professional reference](https://edrm.net/edrm-model/current/)

### 3. HR / Compliance Investigator

**Landing page:** Workplace complaint. Choose grievance, disciplinary investigation, policy breach or specialist compliance review. Use local procedure and policy language. Put US endorsement review on a separate conditional route.

| UI element | Proposed behaviour |
|---|---|
| Primary sections | Allegations · Interviews · Evidence register · Investigation report · Actions |
| Primary action | Record a complaint |
| Fields shown in the working record | Terms of reference, complainant, respondent, allegation, policy clause and version, accounts, evidence on both sides, finding, report recipient, hearing or appeal reference. |
| Order and decision points | Receive complaint → check remit and impartiality → plan enquiries → hear relevant parties → weigh each allegation → submit report. A hearing or appeal has its own owner. Route an out-of-scope allegation for a remit decision. |
| End-to-end acceptance case | Two allegations produce different findings. Submit the investigator’s report with separate reasons, record a manager’s later decision as a separate event and restrict the interview material in the handover. |

[Professional reference](https://www.acas.org.uk/investigations-for-discipline-and-grievance-step-by-step/step-2-preparing-for-an-investigation)

### 4. Forensic Accountant

**Landing page:** Engagement workpapers. Select investigative accounting, damages analysis or expert engagement. Ask the commissioning party and intended use. Use “expert report” when the engagement calls for one.

| UI element | Proposed behaviour |
|---|---|
| Primary sections | Source records · Workpaper index · Tracing schedules · Exceptions · Report |
| Primary action | Prepare a tracing schedule |
| Fields shown in the working record | Statement reference, account, currency, transaction and value date, debit, credit, counterparty, transfer pairing, reversal, source locator, preparer, reviewer and reconciliation difference. |
| Order and decision points | Agree instructions → index and reconcile records → trace and test transactions → resolve exceptions → independently review material calculations → issue the agreed deliverable. Recovery tracking is conditional. |
| End-to-end acceptance case | A transfer appears in two bank accounts and one payment is reversed. Reconcile both accounts, reproduce the schedule, show gross flow and actual loss separately, and prevent a changed source from inheriting the old review. |

[Professional reference](https://www.aicpa-cima.com/resources/download/serving-as-an-expert-witness-or-consultant-fvs-practice-aid)

### 5. Insurance SIU

**Landing page:** SIU referral file. The claims handler owns the claim. The SIU team handles a referred concern. Use insurer-specific referral criteria and authority. Formal examination terminology depends on jurisdiction and policy.

| UI element | Proposed behaviour |
|---|---|
| Primary sections | Referral · Indicators · Loss chronology · Statements · Outstanding enquiries · SIU report |
| Primary action | Triage an SIU referral |
| Fields shown in the working record | Claim and referral IDs, first notice date, date referred, handler, indicator, alternative explanation, original supporting record, investigative disposition and return recipient. |
| Order and decision points | Receive referral → accept, return for more information or record disposition → examine indicators and innocent explanations → interview or obtain specialist evidence → report to handler → record external referral where applicable. Keep coverage and payment decisions distinct. |
| End-to-end acceptance case | An apparent duplicate loss is explained by a corrected invoice. Document how the indicator was resolved and return the report to claims. Closing SIU work leaves the independently recorded claim disposition intact. |

[Professional reference](https://www.insurance.ca.gov/0300-fraud/0100-fraud-division-overview/12-siu/upload/SIU-Training-Compliance.pdf)

### 6. Journalist

**Landing page:** Story file. A reporter works with sources and an editor. Identify attribution terms and confidentiality at interview time. Offer a separate data-reporting route for calculations.

| UI element | Proposed behaviour |
|---|---|
| Primary sections | Reporting to do · Sources · Interviews and quotes · Claims to check · Copy for editing · Corrections |
| Primary action | Request comment |
| Fields shown in the working record | Claim, subject, contact attempt, time sent, reply deadline, agreed attribution, response, related paragraph, editor disposition, published version and correction history. |
| Order and decision points | Pitch → report and verify → seek comment with time to investigate → file copy → editor holds, returns or approves → publish externally or record publication → correct affected versions. An incoming rebuttal can reopen reporting before publication. |
| End-to-end acceptance case | The subject replies with a contradictory primary record. Reopen the affected paragraph and verify it again. Produce a publication copy and an internal fact-check memo. The publication copy omits confidential source identity and private contact notes. |

[Professional reference](https://reutersagency.com/about/standards-values/)

### 7. Researcher / Historian

**Landing page:** Research notebook. First select historical research, reproducibility study or institutional integrity proceeding. Historical scholarship and a formal inquiry have different authorities, records and outputs.

| UI element | Proposed behaviour |
|---|---|
| Primary sections | Collections · Sources · Transcriptions · Research notes · Interpretations · Bibliography |
| Primary action | Record an archival source |
| Fields shown in the working record | Repository, collection, series, box, folder, item, folio, date, source creator, access restrictions, transcription, editorial intervention, citation. For integrity work use allegation, inquiry decision, designated official and authorized report. |
| Order and decision points | Historical route: formulate question → survey scholarship and finding aids → consult and cite sources → compare interpretations → draft and revise. Integrity route: record referral → follow institutional assessment and referral decisions → authorized investigation if warranted → institutional determination. |
| End-to-end acceptance case | Open a manuscript page and its transcription side by side. Preserve an uncertain reading and publish its citation. Opening a separate integrity matter presents its institutional decisions and records the official’s disposition independently of a researcher’s analysis. |

[Professional reference](https://www.historians.org/resource/statement-on-standards-of-professional-conduct/) · [Institutional misconduct route](https://ori.hhs.gov/federal-research-misconduct-policy)

### 8. Genealogist / Family Historian

**Landing page:** Research question. Organise the workspace around a question of identity, relationship or event. Display candidate people, repositories, unsuccessful searches and sources supporting each conclusion.

| UI element | Proposed behaviour |
|---|---|
| Primary sections | Research log · Candidates · Evidence correlation · Conflicts · Proof argument |
| Primary action | Log a search |
| Fields shown in the working record | Repository, collection, search terms, date range covered, result including none found, record locator, informant, candidate, conflict, conclusion and remaining work. |
| Order and decision points | Define the question → plan and log searches → cite and assess each source → correlate evidence → resolve material conflicts or seek more records → write a reasoned conclusion or progress report. A negative search requires its scope. |
| End-to-end acceptance case | Two people share a name and parish. Keep both candidates while evidence conflicts. Log an unsuccessful search with date coverage. Deliver the evidence table and either a defensible conclusion or an explicitly unresolved question. |

[Professional reference](https://www.bcgcertification.org/ethics-standards)

### 9. Individual / Family

**Landing page:** My file. Lead with outcomes such as get a refund, track an application, organise property papers or prepare an emergency binder. A person can work privately without a reviewer or institutional terminology.

| UI element | Proposed behaviour |
|---|---|
| Primary sections | What happened · My papers · What I sent · Replies · Dates · Next step |
| Primary action | Record what I sent |
| Fields shown in the working record | Organisation, what I asked for, amount or outcome, documents sent, date, reference number, response promised by, acknowledgment and actual outcome. |
| Order and decision points | Choose the task → gather relevant papers → state desired outcome → send copies and keep receipt → wait or follow up → verify outcome → finish or escalate. Emergency and family handover binders have their own paths. |
| End-to-end acceptance case | Record a refund request. Acknowledgment moves it to waiting. Only actual repayment or an explicit alternative outcome closes it. Export the selected receipt with unrelated account details removed. |

[Professional reference](https://consumer.ftc.gov/articles/sample-customer-complaint-letter)

## Worked interaction · From contradictory accounts to a reviewed line of enquiry

1. A policing-context case shows **Investigation plan** with open enquiries grouped by assignee and due date. Selecting an enquiry reveals its question, rationale, owner, next action, due date and last return. In a new case the empty-state action is **Open a line of enquiry**.
2. From two accounts with inconsistent times, choose **Open a line of enquiry**. Prepopulate the two passage references and the disputed times. The investigator writes the question and records why it matters. Allow an urgent enquiry to be saved before an exhibit arrives.
3. Inside the enquiry choose **Request a record**, **Plan an interview** or **Link an exhibit**. The same request appears in the existing request register and on the map. A partial return shows the missing item. Selecting a linked table opens an evidence schedule at the relevant row.
4. The investigator records whether the return supports, challenges or leaves the proposition unresolved. A supervisor review, where required by the selected procedure, can return it with a reason. A local user recording a supervisor’s external decision supplies the decision source and date.
5. Closing saves the rationale, evidence reviewed, reviewer or decision source, remaining uncertainty and date. A new statement offers **Reopen enquiry**. The old disposition and the report already issued retain their versions.

**DataLab example.** A line of enquiry is an investigation record. An evidence schedule is a table that can support it. Reuse the table editor for schedules. Before adding an enquiry record type, check whether existing case questions, child actions, evidence requests and decisions together can persist the relationship and its history. Extend only the missing fields or links. For accountants the same table editor should open on account, date, currency, debit, credit, counterparty, source and reconciliation difference. For genealogy it should open on candidate, assertion, source, informant, conflicting fact and interpretation.

## Interaction design across the app

| Surface | Build and verify |
|---|---|
| File list | Default columns should answer the role’s immediate question. SIU sees referring handler, claim number and pending enquiries. A newsroom sees editor, copy deadline and outstanding requests for comment. Individuals see organisation, promised response date and next step. Allow saved column choices. |
| File home | Put the assignment question and scope at top. Under it show due work, awaited responses and decisions requiring this person. Clicking a count opens a filtered list. Show absence of work with one meaningful first action. |
| Working records | Use a list, selected record and evidence inspector on a wide Mac window. At narrower widths push the inspector into a detail view with Back returning to the same row and filter. Save drafts and restore selection after restart. |
| Map | Use professional node labels and a role-specific starting view, e.g. disputed issues and exhibits, accounts and transfers, or candidate ancestors and records. Selecting a node opens the same underlying record as a register row. Expose sources, direction, uncertainty and restricted links. Offer a keyboard-navigable table equivalent. |
| Search | Keep exact search and cited questions distinguishable. Display active file, sources searched, excluded or unreadable material, date filters and why a hit matched. Save the query with its file. Hitting a legacy term such as DataLab should find the relevant schedule. |
| Evidence intake | Show received, admitted, excluded and awaiting decision distinctly. Preserve originals and access scope. Make mobile captures pending until confirmed where the existing flow requires it. A failed import shows which files succeeded and which can be retried. |
| Review and handoff | Distinguish prepared by, decision made by, recorded by and delivered to. A typed name is attribution. Authenticated approval requires verified identity and authority. In single-user mode support an external decision with dated evidence and disclose its origin. |
| Documents leaving the app | Give each output a professional name, audience, version and release preview. Compare internal and external copies. Test redacted text, attachments, confidential-source identities and privilege before export. Record delivery separately from file creation. |
| Language and accessibility | Use native macOS lists, tables, focus order, keyboard commands, VoiceOver headers and status text alongside colour. Speak the same role term the visible control shows. Keep original job names as search aliases. Translate full phrases with plural forms and articles. Avoid deriving meaning from English display strings. |
| Settings, help and recovery | Put privacy, consent, permissions, backup and restore under consistent names. Show the active terminology pack and its scope in Settings. Make contextual help match the actual control. Keep a route to optional tools and legacy outputs. |

## Screen-by-screen destination register

These are internal root destinations, including secondary and retired routes. The “current” column gives the root title. The shell already overrides some titles in selected places. Use role headings from section 2 wherever the target below depends on context. Do not add 63 sidebar entries.

| Stable route | Current root title | Target label or placement | Behaviour to inspect and deliver |
|---|---|---|---|
| `home` | Home | My work / role home | Open the last file, due work and requests awaiting a reply. |
| `ask` | Ask | Ask about this file | Offer a cited question inside an explicit scope. Keep distinct from exact search. |
| `search` | Search | Search | Show scope, filters, exact matches, unreadable items and the passage behind each hit. |
| `work` | Professional Jobs | Work plan | Show active assignments, completed products and optional work by case type. |
| `workCenter` | Work Center | Guided steps | Resume the saved step with its inputs, author and decision history. |
| `registers` | Logs & Trackers | Registers | Offer the actual interview log, request register or research log by name. |
| `dataLab` | DataLab | Role-specific schedules or tables | Open the role’s saved table and show source-backed rows. See nine workspaces below. |
| `handoff` | Handoff & Review | Review and handover | Choose recipient, purpose and issued version. Distinguish preparation from actual delivery. |
| `workspaces` | Workspaces | Document collections | Show which collection supplies the case and the admitted subset. |
| `timeline` | Timeline | Chronology / timeline | Separate event date, source date, uncertainty and dispute. |
| `history` | History | Narrative chronology | Link each dated sentence to a source and flag later corrections. |
| `findings` | Findings | Findings / conclusions | One row per issue with supporting evidence, contrary material and decision state. |
| `notebook` | Notebook | Notes | Distinguish personal notes, shared working notes and cited source material. |
| `dossier` | Dossier | Person or organisation profile | Open the relevant witness, payee, claimant, source or ancestor record. |
| `explore` | Explore | Relationship map | Open at the selected entity and expose sources and uncertainty on edges. |
| `matrix` | Cross-Doc Matrix | Compare accounts by question | Use one question per row, source passages per column and an unresolved state. |
| `compareDocs` | Compare Documents | Compare documents | Preserve document versions and navigate directly to differences. |
| `connections` | Connections | Trace connections | Show individual evidenced links and their dates. |
| `fundFlow` | Fund Flow | Trace funds | Show direction, currency, paired transfers and unresolved destinations. |
| `emailThreads` | Email Threads | Email conversations | Preserve message, attachment and custodian context. |
| `story` | Case Story | Subject chronology | Show the subject and scope in the heading with dated citations. |
| `reasoning` | Reasoning Studio | Analyse causes | Make available when the question concerns a cause. Save hypotheses and contrary material. |
| `hypotheses` | Competing Hypotheses | Compare explanations | Let the user record a competing account and evidence for and against it. |
| `hrStudio` | HR Investigation | Workplace investigation report | Enter through a complaint. Findings, hearing decision and actions have separate owners. |
| `privilegeStudio` | Privilege Log | Privilege log | Enter through matter review with candidate and counsel-reviewed states. |
| `siuStudio` | SIU Report | SIU investigation report | Return the signed-off investigation outcome to the claim handler. |
| `faStudio` | Expert Report | Engagement report / expert report | Select deliverable according to instructions and appointment. |
| `jnStudio` | Fact-Check | Fact-check memo | Check the draft sentence, attribution, source passage and review outcome. |
| `rsStudio` | Evidence Review | Source review / integrity report | Choose archival research or institutional inquiry before selecting a template. |
| `gnStudio` | Proof Argument | Proof argument | Open the research question with citations, conflicts and conclusion together. |
| `ccStudio` | Publish Package | Publish Package (legacy) | Expose only through access to retired saved work. |
| `inStudio` | Emergency Binder | Emergency binder | Open as an independent household task with named contacts and permitted recipient. |
| `dsStudio` | Dispute File | My complaint file | Bundle request, chronology, supporting copies and proof of submission. |
| `sopBoard` | Compliance Board | Policy and procedure review | Record policy version, relevant clause and observed evidence. |
| `review` | Review | Review queue | Name the item type, requester, pending decision and assigned reviewer. |
| `transcripts` | Transcripts | Transcripts | Pair recording position and speaker with the corrected text. Preserve original reading. |
| `insights` | Insights | Gaps and patterns | Open a suggested inconsistency for assessment, with scope and provenance. |
| `changes` | What Changed | Changes since review | Compare the prior reviewed version and identify affected outputs. |
| `knowledge` | Knowledge | People, places and events | Browse entities with source passages and reversible identity decisions. |
| `assertions` | Assertions | Statements in the records | Show speaker, exact passage, date and evaluation state. |
| `answers` | Answers | Saved answers | Reopen the answer with its evidence scope and review date. |
| `audit` | Audit | Custody and decision log | Show append-only event sequence, actor or attributed external actor and reason. |
| `verifyReceipt` | Verify Receipt | Verify an export | Recheck a named issued package and show the verification outcome. |
| `library` | Subjects | People and organisations | Apply the appropriate entity label and default filter by role. |
| `saved` | Saved | Saved items | Restore saved queries, notes or citations in the originating case. |
| `authenticity` | Authenticity | File checks | Show exactly which properties were checked and which require assessment. |
| `citations` | Citations | Citations | Open the exact version and passage. Identify broken or restricted references. |
| `freshness` | Freshness | Items needing recheck | Say which specific change invalidated which review. |
| `trends` | Trends | Patterns over time | Show date basis, missing periods and denominator where relevant. |
| `query` | Query | Advanced search | Expose structured filters and a readable account of the query. |
| `caseload` | Caseload | My open work | List scoped files with deadline, owner, blocker and outstanding requests. |
| `cases` | Cases | Role-specific list | Use existing Matters, Stories, Projects and other role headings. |
| `evidence` | Evidence | Role-specific records | Hold originals, additions awaiting admission and restricted items. |
| `outputs` | Outputs | Role-specific reports and handover | Separate working drafts, reviewed versions and issued packages. |
| `moreTools` | Everything else | More tools | Offer task-searchable tools with role aliases and legacy names. |
| `sources` | Sources | Source collections | Identify origin, access policy, versions and unreadable material. |
| `convert` | Convert | Convert a copy | Preserve original and record conversion and output. |
| `completeness` | Reading quality | Reading quality | Show coverage by file and page, including failures. |
| `live` | Reading progress | Import and reading progress | Expose remaining work, retry and partial availability. |
| `redaction` | Redaction | Redact a copy | Preview outgoing bytes, verify text and record what was released. |
| `guide` | Guide | Help for this work | Show examples using the active case type and actual commands. |
| `sutra` | Constitution | How evidence and decisions are handled | Place in help and explain human decisions with examples. |
| `settings` | Settings | Settings | Keep system and privacy controls stable. Offer terminology and jurisdiction preferences separately. |

## Implementation order and acceptance

| Order | Change | How to implement it and decide when it is finished |
|---|---|---|
| 1 | Capture the baseline | Inventory each string from the root title, plain alias, active case, menu, window title, empty state, sheet, toolbar, notification, help and export. Open the nine supplied scenarios in the present Mac build. Record the route, what the click actually saves and which labels disagree. Use the source matrices as the starting coverage list. |
| 2 | Persist professional context | Extend the current file or case metadata with persona, assignment type, terminology choice and revision. A global preference supplies the default for a new case. Recover existing persona metadata where reliable. For an older file with no reliable match, show neutral language and let its owner set the context. Opening another file, a second window or a deep link must resolve to that file’s context. |
| 3 | Resolve terminology consistently | Extend ShellWords and the existing job and destination catalogues. Key labels by stable IDs and context. Supply list title, singular item, primary verb, empty state, accessibility label and command aliases. Fallback order is assignment and jurisdiction, persona, then neutral. Replace literal labels at callers. Store untranslated stable IDs. Preserve existing links, menu shortcuts, evidence hashes and issued exports. |
| 4 | Deliver one full investigation | Implement the worked enquiry example through intake, assignment, linked requests, partial returns, review, report and reopen. Reuse the existing case map, registers, review queue and export gates. Demonstrate it from the normal sidebar and contextual actions with AI off. |
| 5 | Deliver a materially different second role | Implement the forensic-accounting case from the same engine. The work product must be a reopened, reconciled schedule with source-backed amounts. An eligible-source count or launching a guided step leaves the schedule in progress. This proves context changes behaviour as well as wording. |
| 6 | Deliver the remaining seven workspaces | For each persona, implement its primary register, conditional routes, task forms, handoffs, output template and acceptance case in this brief. Start with the deliverable, then work backwards to its required fields and evidence. Expose secondary tools only on relevant routes. |
| 7 | Make completion evidence-based | Reuse the existing runner, status and non-applicable records. A draft can be opened and saved early. Require the relevant evidence and authority when recording the completed operation. Persist interruption, refusal, partial return, review requested, returned for revision and reopening when applicable. Separate due dates from hard prerequisites. |
| 8 | Verify every entry point and migration | Test sidebar, command palette, keyboard shortcut, case map, Help, reopened case, deep link, export and restore. Upgrade a pre-change profile with saved work in all nine personas and retired content. Confirm old searches and old exports still open. Never rewrite the label inside an already issued document. |
| 9 | Validate working language with intended users | Have a practitioner perform the role’s scenario using their usual documents with identities removed, or a realistic substitute. Ask them to name the next action before revealing it. Record unfamiliar terms, missing records, premature completion and incorrect decision authority. Revise the pack and repeat the failed route. Record locale and type of practice with each observation. |

### Engineering details for safe rollout

- **Workflow transitions.** Use the existing job ID and case ID to locate the current work product. Saving twice or retrying after interruption must lead back to the same draft. Give each issued revision a distinct identity. Introduce assignment-specific prerequisites where there is a genuine dependency. New evidence can return one claim, schedule or enquiry to review without restarting an entire file.
- **Maps and ledgers.** A map edge records the relationship asserted, source version and review state. Case, source, event and person identities remain common across personas. Filtering for a particular role must not make a disputed identity appear established. Recalculate affected views when an identity merge is reversed.
- **Permissions and handoffs.** Reuse access checks in the service layer across buttons, commands and export. Hiding a menu item alone does not restrict access. Store separate fields for the person recording a decision, the attributed decision-maker and the evidence of authority. Do not silently introduce network accounts or require a second app user for an external decision.
- **Jurisdiction and language.** Provide neutral English defaults. Tag policing vocabulary by relevant jurisdiction, discovery and deposition by forum, US endorsement terms by regulator and formal insurance examinations by policy and locale. For an India-targeted pack, obtain local source language and practitioner review for each selected route before describing that pack as locally validated. A device locale alone cannot identify the applicable procedure.
- **Evidence and privacy.** Reuse shared scope, custody, policy, citation and release checks underneath every term. A role switch cannot change an underlying finding or increase access. Scope expansion invalidates the relevant earlier review and leaves earlier issued records reproducible. Keep personal data out of external templates unless selected and authorized.
- **Acceptance beyond labels.** For each CSV row test the named task with an input, persisted professional work product and evidence or decision that can be reopened. Run one happy path plus the relevant exception. For the nine end-to-end cases additionally test refusal or return for revision, partial evidence, interrupted save, role switching, prior file compatibility and an issued output. Use the actual exported file to verify omissions and redactions.
- **Release evidence.** Track source-inspected, implemented, automated test passed, observed in the signed app and practitioner-validated separately. For a claimed locale or workflow, retain the build revision, fixture, observed issue, issued sample and result of the practitioner review. The existing map readiness matrix makes a similar distinction. Do not inherit its test status for this redesign.

## Module inventory cross-check

These entries come from the generated inventory at the audited revision. Use this list when checking discoverability and settings after the redesign. The existing classification and default are copied for reference. A default-on module can still require permission or entitlement. For all modules test the intended route with the current configuration; settings copy should name the action and explain its effect. System, security and diagnostic controls can retain consistent terminology across professions. The inventory is generated from ProductModule; change the source and regenerate it when a disposition actually changes.

| Module key | Current settings title | Current classification | Default |
|---|---|---|---|
| `advancedSearchSyntax` | Advanced search syntax | CORE | On |
| `searchCoverageBadge` | Search coverage badge | CORE | On |
| `signedReceipts` | Signed import and export receipts | CORE | On |
| `userTags` | Tags | CORE | On |
| `deepLinks` | Links to passages (kalsmritikosh://) | CORE | On |
| `shortcutsActions` | Shortcuts actions | OPTIONAL | On |
| `commandPalette` | Command palette | CORE | On |
| `ledgerRelocation` | Move the ledger to another disk | OPTIONAL | On |
| `importQueue` | Import queue | CORE | On |
| `proofBundles` | Proof bundles | SPLIT | On |
| `gapMap` | What is missing | MERGE | On |
| `corroborationMeter` | Source counts | MERGE | On |
| `devilsAdvocate` | Look for contradicting evidence | MERGE | On |
| `timeTravel` | Filter by document date | SPLIT | On |
| `liveFactCheck` | Fact-check my writing | MERGE | On |
| `archiveSelfScore` | Archive self-test (diagnostic) | INTERNAL | Off |
| `leastDataOnline` | Send the least data | CORE | Off |
| `statementDrift` | How an account changed | OPTIONAL | On |
| `caseSlices` | Signed case slices | SPLIT | On |
| `answerPath` | How this answer was found | CORE | On |
| `livingDossiers` | Living dossiers | MERGE | On |
| `annotations` | Highlights and notes | CORE | On |
| `emailAuthenticity` | Email authenticity checks | SPLIT | On |
| `specPSTReader` | Outlook PST reader (MS-PST) | CORE | On |
| `nearDuplicates` | Near-duplicates | SPLIT | On |
| `legalProduction` | Production sets | SPLIT | On |
| `exportFormats` | More export formats | SPLIT | On |
| `appLock` | Lock with Touch ID | CORE | Off |
| `byteRangeItems` | Very large items | CORE | On |
| `devonthinkImport` | Import a DEVONthink database | OPTIONAL | Off |
| `sendToDevonthink` | Send to DEVONthink | OPTIONAL | Off |
| `timelineGraph` | Timeline and relationship views | MERGE | On |
| `proactiveAlerts` | Alerts | OPTIONAL | On |
| `smartCollections` | Automatic rules | SPLIT | On |
| `captureExtensions` | Import from iPhone or iPad | SPLIT | On |
| `spotlightIndex` | Show in Spotlight | OPTIONAL | Off |
| `issueChronology` | Issues and chronology | MERGE | On |
| `communicationAnalysis` | Who talks to whom | OPTIONAL | On |
| `watchlists` | Watchlists | OPTIONAL | On |
| `reviewCoding` | Review coding | SPLIT | On |
| `studioOutputs` | Briefings, FAQs and mind maps (retired) | RETIRE | Off |
| `menuBarAsk` | Ask from anywhere | OPTIONAL | On |
| `imageIntelligence` | Similar images | OPTIONAL | On |
| `locationMap` | Places | OPTIONAL | On |
| `notesImport` | Import notes apps | OPTIONAL | On |
| `onlinePIIMasking` | Mask personal details before sending | CORE | Off |
| `questionMonitors` | Watch a question | OPTIONAL | Off |
| `customEntityTypes` | Your own record types | OPTIONAL | On |
| `riskScore` | Review priority (documents) | SPLIT | On |
| `ocrUpgrade` | Improved text recognition | CORE | On |
| `extraParsers` | More file types | SPLIT | Off |
| `mailRecovery` | Deleted email recovery | OPTIONAL | On |
| `teamReview` | Team review over a shared folder | DEFER | Off |
| `onlineAnswers` | Answers with your own cloud AI key | OPTIONAL | Off |
| `writtenNotes` | Your own notes | CORE | On |
| `userGroups` | Your own folders | MERGE | On |
| `filingSuggestions` | See Also and filing suggestions | OPTIONAL | On |
| `richDocuments` | Rich text notes and PDF marks | SPLIT | On |
| `folderSync` | Sync through a folder | OPTIONAL | Off |
| `contentCreatorPersona` | Content creator persona (retired) | RETIRE | Off |

## Handover to engineering

The companion file `Persona_Job_Change_Matrix.csv` contains one row per active job. The job’s professional task is the required outcome. The shared-service check tests the underlying technical route as a second check. For a privilege log, for example, a working general register is insufficient until it records the relevant candidates, counsel’s decisions and a usable outgoing log. Treat equivalent labels as retain decisions. Use the proposed alternatives where they clarify the work in the target context.

[Audited commit](https://github.com/sasmalgiri/kalsmritikosh/commit/1f20351043de73e8e1b8e4fe7e8d232219f4adee) · [Shipping decisions](https://github.com/sasmalgiri/kalsmritikosh/blob/1f20351043de73e8e1b8e4fe7e8d232219f4adee/SHIP_DECISIONS.md) · [Module inventory](https://github.com/sasmalgiri/kalsmritikosh/blob/1f20351043de73e8e1b8e4fe7e8d232219f4adee/docs/CAPABILITY_INVENTORY.json) · [Existing GUI walk routes](https://github.com/sasmalgiri/kalsmritikosh/blob/1f20351043de73e8e1b8e4fe7e8d232219f4adee/scripts/gui-walk-routes.sh)
