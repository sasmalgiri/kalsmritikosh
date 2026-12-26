# Persona walk 2026-12-07 — the Evidence area

The owner showed Evidence ▸ Processing: an engine dashboard (Files, Objects, Chunks, Entities, Causal links,
Counterfactuals, Memories, In flight, "LLM budget", a red "Health & self-check — a check failed") sitting as an
everyday tab. No investigator, lawyer, accountant, journalist, researcher, genealogist or person with their own matter
works in those words.

These pictures are drawn off-screen by `KalsmritikoshTests/PersonaWalkEvidenceTests.swift` (`walk()`) with the app's
real state on a temporary ledger: three documents read (a payments memo, a bank statement CSV, interview notes) and one
that could not be read (a "PDF" that is not one). The persona is chosen in the test host's own preferences only.
Each is 860 px wide.

## What changed for everyone

- Tabs: **Sources · Subjects · Reading quality · Reading progress** (were Sources · Library · Completeness · Processing).
  ⌘K, the sidebar and help use the same names.
- **Reading progress** (new everyday tab): Read / Still reading / Could not be read, one headline, one next-step
  button, Pause or Resume reading, and — when an internal check fails — one calm line ("A maintenance check found
  something to tidy …"). The engine dashboard is unchanged and opens from **Technical details…** (`technical-details.png`).
- **Subjects** (was Library): plain heading and lead; "members" → "people and things"; an empty list says why in plain
  words with a next step ("Search what was read"); the engine's diagnosis stays under a "Technical details" disclosure.
- **Reading quality** (was Completeness): filters Not read / Read poorly / Scanned pages / Mostly quoted replies; rows
  say Read well / Partly read / Read poorly; loader, streams, confidence score and "stub" are in the row's tooltip.
- **Sources**: headed in the persona's words, with where their per-case work is kept and an "Open Cases" button;
  "Parsed / Embedded" → "Read / Ready for questions"; "Evidence-ready / Analytical" → "Ready to cite / Analysed";
  status chips in plain words (the reader's own term in the tooltip).

## Persona × tab

| Persona | Tab | Picture | What they see now |
|---|---|---|---|
| Investigator | Reading progress | `investigator-live.png` | "3 evidence items read · 1 could not be read", counts, "See which ones in Sources", Technical details… |
| Investigator | Sources | `investigator-sources.png` | "Evidence items"; exhibit numbers and the custody record are kept per case ▸ Evidence |
| Investigator | Subjects | `investigator-library.png` | "Subjects that recur across your evidence"; empty state in plain words, "Search what was read" |
| Investigator | Reading quality | `investigator-completeness.png` | "How well each of your evidence items was read"; Read well chips; plain filters |
| Lawyer | Reading progress | `lawyer-live.png` | "3 documents read · 1 could not be read" |
| Lawyer | Sources | `lawyer-sources.png` | "Documents for your matters" (disclosure, correspondence, pleadings); exhibit numbers, privilege review and the production set with Bates numbers kept per matter |
| Forensic accountant | Reading progress | `forensicAccountant-live.png` | "3 records read · 1 could not be read" |
| Forensic accountant | Sources | `forensicAccountant-sources.png` | "Statements, ledgers and records"; statements imported per engagement by account and period, every figure keeps its page |
| Journalist | Reading progress | `journalist-live.png` | "3 source documents read · 1 could not be read" (the Sources line: which source backs each claim and the right of reply, per story) |
| Genealogist | Reading progress | `genealogist-live.png` | "3 records read · 1 could not be read" |
| Genealogist | Sources | `genealogist-sources.png` | "Records" (certificates, census returns, parish registers); which record proves each step, per research case |
| Individual | Reading progress | `individual-live.png` | "3 papers read · 1 could not be read" |
| Individual | Sources | `individual-sources.png` | "My papers"; "The papers for one dispute are put in order in its file: open your file ▸ Evidence" |
| SIU | Reading progress | `siu-live.png` | "3 documents read · 1 could not be read" (Sources: "Claim documents"; exhibit numbers and custody per claim) |
| Compliance or HR | Reading progress | `compliance-live.png` | "3 evidence items read · 1 could not be read" (Sources: exhibit numbers and the case log per case) |
| Researcher | Reading progress | `researcher-live.png` | "3 sources read · 1 could not be read" (Sources: "Papers, data and notes"; which source supports each finding) |
| (all) | Technical details… | `technical-details.png` | The unchanged engine dashboard, now titled "Technical details", one click from Reading progress |
