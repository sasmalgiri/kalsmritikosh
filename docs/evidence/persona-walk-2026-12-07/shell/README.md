# Persona walk 2026-12-07 — the window shell

Drawn off-screen by `KalsmritikoshTests/PersonaWalkShellTests.swift` (`drawShell`) on a temporary ledger holding two of
each persona's own cases; the persona is chosen in the test host's own preferences only. 860 px wide.

- `shell-window-<persona>.png` — the sidebar and Home, for each of the nine professions offered.
- `shell-cases-<persona>.png`, `shell-newcase-<persona>.png` — the list and New for the lawyer, genealogist and individual.

## What changed

| Before | Now |
|---|---|
| Sidebar "YOUR WORK · LAWYER OR LI…" cut off by Change | "YOUR WORK" and Change, the profession on its own line |
| Sidebar "Cases" for everyone | The persona's word: Matters, Stories, Projects, Claims, Engagements, Research cases, My files, Cases |
| Home "Start an investigation" / "Resume a case" | "Start a matter" / "Resume a matter" (investigators keep "Start an investigation") |
| List "Every investigation from intake to closure", "New case…" | A lead in the persona's words, "New matter…", "New file…" |
| "awaiting triage" and "holds not acknowledged" for everyone | Only for work that takes in reports (investigator, SIU, compliance, lawyer, forensic accountant); holds also shown when there are any |
| New case's "How it came in and what was reported" for genealogists, researchers, journalists | Only for work that takes in reports |
| Sidebar "More tools" right under a "Tools" menu | "Everything else" |
| Menu bar "Case Review" (only acts on contradictions) | "Contradictions" |
| Menu bar "Screens": "Evidence Bar Chart (Answer Journal)", "Claim Canvas", "Graph Explorer", "Table Workbench (DataLab)" | "Go": Past Answers and Their Evidence, People and Connections, Report and Sign-Off, Tables and Figures |

## Still seen, not changed here

- ~~Home's work cards for the lawyer say "case chronology" and "case workspace".~~ Fixed 2026-12-08: "Build a matter
  chronology", "Open a matter workspace", "Add matter documents" (PersonaWorkCatalog).
- ~~The list's columns ("Case", "Severity") and the "Triage" stage chip are the same for every persona.~~ Fixed
  2026-12-08: the first column is the persona's word ("Matter", "Research case", "My file"); "Severity" is "Priority"
  where no reports are rated; the Intake/Triage chip reads "Just started"/"Deciding" for the journalist, researcher,
  genealogist and individual (ShellWords.caseColumn / severityTitle / stageLabel; the stored values are unchanged).
  Picture: `followup-cases-individual.png` ("My file", "Priority", "Deciding").
- ~~The sidebar's "Professional Jobs" reads oddly for someone with their own dispute.~~ Fixed 2026-12-08: it is
  "Guided steps" for the individual (sidebar, window title, Everything else, help; ⌘K finds it by either name); the
  destination is the same screen (ShellWords.jobsTitle, Destination.personaTitle).
- The File menu keeps one "New case…" for everyone (menus are not per persona). Still so.
