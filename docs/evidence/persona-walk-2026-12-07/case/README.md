# Persona walk 2026-12-07 — inside a case

Drawn off-screen by `KalsmritikoshTests/PersonaWalkCaseTests.swift` on a temporary ledger: one case (two documents, two
people, an issue, chronology entries, a note, a task, an exhibit and a bank statement) opened under each of the nine
professions offered. Every screen (map, seven sections, case tools, Money) is drawn for every persona; these 14 are kept.
The persona is set for the test case only, in the test host's own preferences. 860 px on white.

## What changed

| Before | Now |
|---|---|
| Back button "Cases" for everyone | The list's name from ShellWords: Matters, Stories, Projects, Claims, Engagements, Research cases, My files |
| Title, stage and six controls on one row: "Was the supp…", "Add document / s…", "Case ma…" | Title, stage and the map/sections switch on the first row; Add documents, Auto-fill, Search and Ask on a second row, unwrapped |
| "This case at a glance — what the investigation is to answer" | "This matter at a glance — what the matter is to answer" (investigators and compliance unchanged) |
| "job-result row(s) not yet reviewed" | "result(s) from Professional Jobs not yet reviewed" |
| Next step "Rate the complaint and decide whether to investigate…" for every persona | Lawyer, SIU, forensic accountant: "Rate what came in and decide whether to take this matter on…"; journalist, researcher, genealogist, individual: "Decide whether to take this story on, or set it aside with a reason." Also the "add sources", "frame the questions" and "findings" steps |
| Next steps pointed to "Plan & allegations" | The tab's own name ("Plan & issues", "Plan & points") |
| "Investigation plan — how the case will be run" for everyone, above the issues | "Matter plan", "Story plan", "Project plan", "Engagement plan", "Research plan", "My plan"; for work that takes in no reports the questions come first and the plan after them; "Interviews" becomes "People to speak to" there |
| Evidence request "For allegation" | "For issue", "For claim", "For point" … (also in the map's request form) |
| Preservation notices, redaction log and review batches open for a journalist, researcher, genealogist or individual | Folded under one disclosure for them until one is used; open as before for the others |
| "Chronology (investigator entries)" | "Chronology (your entries)" |
| Case log showed codes: "moneyStatementRecorded", "allegationAdded", "viewed" | Words: "Money statement recorded", "Issue added" (the persona's word), "Viewed"; the exported log keeps the codes |
| The persona's outputs only inside Case tools ▸ Found in the documents | Also first in Log & exports ▸ Export |
| Case tools list heading "Your everyday engagement to…" cut off | "Your everyday tools" |

## Still seen, not changed here

- ~~The stage chip reads "Intake" and the Overview keeps Triage and Intake sections for every persona.~~ Fixed
  2026-12-08: for work that takes in no reports (journalist, researcher, genealogist, individual) the chip reads "Just
  started" / "Deciding", and the sections are "Whether to take it on" and "Where it started", folded (one click away;
  nothing removed). Those who take in reports see them as before. Picture: `followup-genealogist-overview.png` ("Just
  started", "Auto-fill this research case", "Search the research case's records", "Ask about this research case").
- ~~"Search case evidence", "Ask about this case" and "Auto-fill this case" keep "case".~~ Fixed 2026-12-08: "Search
  matter evidence", "Ask about this matter", "Auto-fill this matter" for a lawyer; "Search the story's sources",
  "Search my file's papers", "Ask about my file" and so on (ShellWords; the case map's search and the search panel's
  heading too). Help quotes the investigator's names and the Guide says each persona's (PersonaEveryday.personalised);
  HelpRegistryTests.controlsExist checks both.
- ~~Tasks: the date basis reads "Investigator's target (not a legal deadline)" for everyone.~~ Fixed 2026-12-08: "Your
  target (not a legal deadline)".
- ~~Money: the figures come after the entry form, also for the forensic accountant.~~ Fixed 2026-12-08: the figures
  first, then "Record one amount" and the import. Picture: `followup-siu-money.png`.
- The map's own header repeats the title and keeps "Preview". Still so.
