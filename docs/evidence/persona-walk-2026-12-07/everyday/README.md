# Persona walk 2026-12-07 — Search, Ask, Settings, Help, Everything else, Professional Jobs

Drawn off-screen by `KalsmritikoshTests/PersonaWalkEverydayTests.swift` (`drawEveryday`) on a temporary ledger holding one
of each persona's own cases; the persona is chosen in the test host's own preferences and passed to the views as
`personaOverride`. On white, 860 px wide. Twenty pictures:

- `everyday-search-<persona>.png` — Search ▸ Find words over the whole library (investigator, forensic accountant, genealogist, individual).
- `everyday-caseSearch-<persona>.png` — Search inside a case (lawyer, SIU).
- `everyday-ask-<persona>.png`, `everyday-askCase-lawyer.png` — Ask over the library (journalist, researcher) and in a matter (lawyer).
- `everyday-tools-<persona>.png` — Everything else (investigator, lawyer, forensic accountant, individual).
- `everyday-help-<persona>.png` — Help (lawyer, genealogist).
- `everyday-settings-<persona>.png` — Settings (compliance, genealogist).
- `everyday-jobs-<persona>.png` — Professional Jobs (lawyer, SIU, individual).

## What changed

| Before | Now |
|---|---|
| Search: "Search your knowledge base", "Word search runs instantly across every passage" | "Search all your records / papers / evidence items", a line of what this profession looks for, and three of its own searches as buttons ("Payments to Kestrel over 10,000", "Every spelling of Ghosh", "My deposit payment") |
| Case search: only the operator reference under an empty field | The profession's line and three example searches first; each one fills the search text (a valid case search, checked by the test) and runs only on Search |
| Ask's composer: "Message Investigations Made Easy…" | "Ask about this matter — for example: When was the notice of termination served, and by whom?" (still no suggestion grid, P8.3) |
| Settings: "it picks the best on-device model for your Mac automatically" (no local model is offered, AI-42) | What is set here in plain words, naming the person's kind of case |
| Help: the nine recipes in the mandate's order, nothing about the person's day | "Your working day" card naming the screens in order, "Open your recipe", the person's recipe listed first; each recipe opens with its working day and names the profession's own New label ("New matter…") |
| Everything else: one list in engine names (Timeline, Dossier, Cross-Doc Matrix, Fund Flow…) | "Your everyday tools" first, in the profession's words ("Privilege log", "Where the money went", "Black out private details"); the full list unchanged below |
| Professional Jobs: all nine professions in a grid on top; "Start here — open a case", "New case…" for everyone | "Your profession: Lawyer / Professional Reviewer" on one row with "Other professions…" (the grid, unchanged); "Start here — open a matter", "New matter…" (the same sheet); the profession preselected from Your work |

## Still seen, not changed here

- ~~Get started (Help) still says "Press “New case…” (in Cases, …)" for everyone.~~ Fixed 2026-12-08: the Guide shows
  every topic with the persona's own button names ("Start a matter. Press “New matter…”", "“Ask about my file”");
  the generated manual keeps the investigator's names and a note lists the others.
- ~~Help's header buttons are cut off at this width ("Replay the tutoria…").~~ Fixed 2026-12-08: they go onto two lines
  when one line would cut them off (ViewThatFits). Picture: `followup-help-lawyer.png` (also "Start a matter. Press
  “New matter…”" and "“Ask about this matter”" in Get started).
- ~~Everything else's full list keeps engine names and a few doubles.~~ Fixed 2026-12-08: a screen already under "Your
  everyday tools" is not listed again below; the full list uses everyday names ("One question to every document",
  "Privilege log", "Custody and decision record"), the screen's own name in the tooltip; ⌘K finds either name.
  Picture: `followup-tools-lawyer.png`.
- ~~Ask's header popover still says "The engine retrieves evidence … has domain experts analyse it".~~ Fixed
  2026-12-08: "The app finds the parts of your documents that bear on the question, reads them, and writes an answer
  that names where each point comes from."
- Settings' group names (Answering & modes, Modules, Background maintenance) are the same for everyone.
- Professional Jobs' job cards keep their catalogue titles ("Damages ledger", "Party & alias resolution").
