# Case workflow — evidence (2026-12-10)

Owner request: "we need each case inner workflow to be saved as well so user can later manipulate them".

## What is shown

- `way-of-working.png` — Case tools ▸ **Way of working** ("Steps and plan" part), drawn off-screen by
  `CaseWorkflowRenderTests` on the investigator's walked case (the AppState the app boots, on a temporary ledger; the real
  view in a borderless window that is never shown; 860 × 1500 pt). The case used the built-in template "Internal misconduct
  or an incident"; then a task was moved to the top, renamed and given to Rita, and another task's due date was moved.
  Shown: the template the case used with what it added and left; the plan with its four labelled fields; the question; the
  ten tasks in the person's order, each with status, due date (confirmed, or **Proposed due** in orange with **Confirm
  due date**), who does it, up/down arrows and its **History (n)**; the automation setting, the map layout and saved views.
- `templates.png` — **Manage templates** (900 × 620 pt): the template saved from that case ("Supplier double payment"),
  edited to a second version, with version 1 compared with version 2 ("What changed": a question added, a task added with
  its day). Built-in templates are listed below the person's own, marked by their section.
- `render.txt` — what the render run recorded: what the built-in template added, what the saved template holds and what was
  left out of it (by kind and count), and the comparison lines.
- `test-runs.txt` — per-suite counts of the runs below.

## Built

- **The way of working** (`CaseWorkflowService.workflow`): plan, questions with their state, tasks in the person's order
  (v232 `case_task_order`, every order kept, newest wins; until then by due date — confirmed, else proposed — then when
  added), each task's own history, automation policy, saved views, templates used. Editable in place through the existing
  services with their access checks: reorder (arrows + VoiceOver actions), rename, who does it, due date, status, withdraw
  (kept, reopenable), confirm a proposed due date, edit the plan, add/reword/withdraw a question (rewording keeps the earlier
  words through the record's before/after copy; refused once decided). Every change is in the case log.
- **Task history**: not a new table — the task engine already recorded every status change before → after
  (`professional_task_reviews`) and every due date (each `deadlines` row is kept; the one before it is the earlier date) and
  proposals (`deadline_candidates`). The brief's survey said status and due had no history; that was not quite so, so the
  history is read back rather than duplicated. Who-does-it and rename now write their before → after into the same review
  row's reason. **What changed** now lists status and due changes as *recorded when they happened*; the old
  compared-with-seen-position entries remain only for tasks with no recorded history since then.
- **Templates of your own** (`CaseWorkflowLibrary`, v232 `workflow_templates` + `workflow_template_states`): saved from a
  case (structure only), edited (each save a new version; a save that changes nothing makes none), duplicated, withdrawn and
  brought back (never deleted; UPDATE refused, DELETE only in a full erase), compared, exported (JSON with version and a
  SHA-256 checksum, receipt via `ExportCenterView.writeReceipt`) and imported (format, unknown fields, checksum and content
  checked; refused otherwise). Built-in templates can be copied into one's own.
- **Keeping case content out** (`WorkflowContentGuard`): the case's people (and reporter, people named, who works on it),
  people named elsewhere in the library (whole names), document names, the case title, reference numbers and the place,
  names the app read in the case's documents, emails, phone numbers, record identifiers, quoted passages, amounts, dates,
  long numbers — and, in questions and task titles, two or more capitalised words inside a sentence — become placeholders
  ([person], [document], [reference] …). What was left out is shown and kept with the version, by kind and count only.
  Assignees become roles. Withdrawn tasks, decided findings, saved views' search words and hidden/folded cards are not
  copied. A hand edit or an import that names a known person (two words or more), an email, a document name, a quoted
  passage, a phone number or a record identifier is refused.
- **Using a template**: New case sheet (built-in and "Your templates" together, marked; plus "Manage templates…"), Case
  tools ▸ Way of working ▸ "Use a template…", the case file's Plan "Apply a template" menu and the persona starter case all go
  through `CaseWorkflowService.apply`, which adds only what is missing (plan's empty parts, questions, tasks — due dates
  proposed from the start date, roles mapped to the case's owner / reviewer / the person applying — automation only when the
  case never set its own, saved views, the map layout for a new case), says what it added and skipped, and records the
  template and version (v232 `case_workflow_template_uses`).
- **Audit**: new chain source `workflowTemplate` (v232 rebuilds `audit_chain` with the tombstone triggers and the chain's
  own guards dropped and made again; the template uses get a tombstone trigger). Template versions, withdrawals and a case's
  uses are sealed (payloads hold digests, never the body).
- **Reach**: Case tools ▸ "Way of working" (it takes Automation's place in the list; Automation is its second part — 20
  tools, still 15 listed), ⌘K ▸ "Manage templates", the New case sheet. Help topics `task-case-way-of-working` and
  `task-workflow-templates`, 15 control-help entries; `docs/USER_MANUAL.md` and `docs/HELP_COVERAGE_MATRIX.md` regenerated
  from the renderings `HelpRegistryTests` attached to the run.

## Tests (final build unless said)

New: `CaseWorkflowTests` 13/13 passed; `CaseWorkflowRenderTests` 1/1 passed. Every suite in `test-runs.txt` passed except:
- `HelpRegistryTests/generatedDocsMatch` and `LovableProgramTests/l8EmptyStatesNameNextStep` failed in run b1 (the docs were
  not yet regenerated; one empty state lacked its next step) — fixed, both pass in b2 and b3.
- `SmartMapAcceptanceJourneyTests/decisiveJourney` failed once in the heavy b2 mix ("unrelated positions stay where they
  were", after 493 s); run on its own it passed in 4 s (run "acc"). It does not touch the code changed here; recorded as a
  load-dependent flake, not fixed.
- Runs b1 and b2 were on the build before the last two small changes (the default task order and the left-out sentence's
  wording); b3 and b4 re-ran the suites those changes touch on the final build.

## Weak or not done

- The map layout of a template is applied only to a **new** case (the case tools sit over the open map, which keeps its
  own layout choice in memory and would overwrite a preference written under it); on an existing case the report names the
  layout to choose beside the map's strip. Changing the layout is not in the case log (it is a preference on this Mac, as
  before).
- "Everything else" has no new entry (its counts are pinned by `LovableProgramTests.l2SurfaceCounts`); the templates screen
  is reached from the case tools, the New case sheet and ⌘K.
- Cases have no separate checklist store; a way of working's steps are its tasks, so templates carry no "checklist" part.
- Questions keep their numbers (A1, A2 …): they are not reordered — only tasks are.
- The content guard is pattern-based. It cannot know every organisation or place a person types: a firm named in a sentence
  that starts with it ("Dalvoria Traders paid…") is kept unless the app read that name in the case's documents. Saving shows
  what was left out so the person can check before using the template; the editor and the import refuse known names.
- The Audit screen's list does not show template versions as their own rows (the case log shows a case's saves and uses;
  the versions are sealed and checked by "Verify integrity").
- No interactive GUI walk was run; the pictures are off-screen renderings.
