# CLAUDE.md — kalsmritikosh (formerly Atlas Chronica Memora)

You are working on **kalsmritikosh**, a macOS-native private knowledge system. It ingests
a user's entire document/email archive in place, builds a structured ledger (entities,
dated events, timeline, relationships, distilled memory), and answers questions through
specialist experts behind an evidence gate — fully on-device.

This is NOT a chat-with-files RAG app. The intelligence lives in the database, not the model.

## Authority chain (updated 2026-12-12)
Current, newest first (each governs where it is more specific than what follows):
1. **Owner decisions 2026-12-12** (`SHIP_DECISIONS.md`): publisher Shrabani Sasmal (display text only — identifiers such as
   `ecosanskritiinnovation.*` never change); terms and in-app notices in the ten languages as machine translations, the
   English text governing; `.avi`/`.mkv`/`.webm` read as far as macOS allows, no third-party dependency; Highest Precision
   adds a text-only reading and the page-picture re-read cost is accepted; the app ships without counsel and without owner
   checking (pilot, native/practitioner review, VoiceOver person check, 8 GB Mac, live blind run waived), with the honest
   disclosures kept; accuracy bar 98 %.
2. **Owner instructions 2026-12-10 — 11 languages and country context** (`docs/owner-instructions-2026-12-10/`: the
   Final Language and Country Instructions, Deep Engineering Instructions, Nine Persona Workflows, Professional Workspace
   Specification and the Persona Job Change Matrix; CS1–CS6 in that merge order; supersedes English-only v1).
3. **The Lovable rule 2026-12-06** (`docs/LOVABLE_PROGRAM.md`): no publishing until every condition is met or the owner
   waives it in writing; no new features outside the programme.

Earlier, still in force where not superseded:
The 2026-10-30 completion mandate is the owner's
`Investigations_Made_Easy_App_Store_Completion_Instructions_2026-10-30-2.md` (outside the repo; the updated mandate with §11 subscriptions and §6 beginner help) plus the pricing/help strategy of the same date; its execution
record is `docs/FINAL_BRIEF_EXECUTION.md` §E6, the candidate packet `docs/RELEASE_CANDIDATE.md`, the gates
`ci/release-gates.json` (`bash scripts/release-check.sh`). Below it, the older chain (GOV-002, 2026-07-22) applies:
The active plan is the **Production Readiness Instruction Pack** and the repo backlog, not
the legacy `TASKS.md`. Authority order:
1. `01_MASTER_PRODUCTION_DIRECTIVE.md` + `03_LOCKED_PRODUCT_CONTRACT_AND_MOAT.md` (in the pack)
2. `SHIP_DECISIONS.md` (CURRENT locked contract) + `PRODUCTION_STATUS.md`
3. The relevant subsystem file in the pack + `PRODUCTION_BACKLOG.csv`
4. Committed code, then tests/measured reports
5. Older roadmaps / `TASKS.md` — reference only (PARTIALLY SUPERSEDED)

No claim of completion without the required verification level (see the pack's status
vocabulary). A build passing is never release verification.

## Prime directive (LEGACY — superseded by the Authority chain above; "one task per session" and the T<n> commit format no longer apply)
Execute the tasks in `TASKS.md`, strictly in order, **one task per session**.
Do not start a task without reading its full spec. Do not do work outside the task's scope.
When the task's acceptance checks pass, commit and stop.

## Build & verify ritual (LEGACY form — today: build, the targeted test suites of every changed type, `bash ci/guards/run-all.sh`, the model-name grep below; commit each logical change separately)
1. Build the `BuildProject` scheme — must be green.
2. Grep guard — must return NOTHING:
   `grep -rniE "qwen|gemma|deepseek|llama|mistral|nomic|gpt" Experts/ Brain/ Knowledge/ Retrieval/ Ingestion/`
3. Run the in-app SmokeTest against the ProjectDelta fixture (Resources/Fixtures/ProjectDelta).
4. Run the task's own acceptance checks (listed per task).
Commit message format: `T<n>: <task title>`.

## Architecture invariants — NEVER violate, NEVER "improve"
- **Capability discipline.** No model names anywhere in Experts/, Brain/, Knowledge/,
  Retrieval/, Ingestion/. Experts ask `context.capabilities.resolve(spec)` for
  reasoning/summarization/extraction. Model names live ONLY in Routing/Providers,
  ModelManifest, AppState, SettingsView.
- **One ledger.** Single SQLite database behind the `actor Database`
  (Storage/Database/DatabaseStack.swift). The raw sqlite3 pointer never escapes the actor.
  All access through the repository classes in Storage/Repositories/.
- **Experts are stateless.** They read the ledger at question time via HybridRetriever
  and return ExpertFindings. They never persist, cache, or own data.
- **Formats die at ingestion.** Everything becomes a KnowledgeObject + chunks + entities
  + events. Nothing in Brain/Knowledge/Retrieval may branch on file type.
- **Privacy is enforced, not promised.** PrivacyGate filters cloud providers out of
  capability resolution. Never add a network call outside Routing/Providers.
- **Retrieval priority.** Memory → Timeline → Entity → FTS/metadata → Summary → Graph →
  Vector. Structure answers first; similarity is the last resort, not the first.
- **Schema changes** only via a new versioned migration wrapped in SAVEPOINT
  (see Storage/Schema/). Never edit a shipped migration.

## Mental model glossary
- **KnowledgeObject (KO):** normalized unit of ingested content, format-agnostic.
- **Ledger:** the whole structured store — canonical entities (+aliases), mentions,
  dated events, relationships, MemoryObjects (+MemoryChange log), summaries, chunks,
  FTS, vectors. Every fact carries source IDs, a date, and a confidence.
- **Enrichment ladder:** Tier 0 parse (seconds) → Tier 1 structure (minutes) →
  Tier 2 deepen: vectors + LLM extraction (background) → Tier 3 deep study (on demand).
- **Canonical entity vs mention:** a mention is a name occurring in one document;
  a canonical entity is the real-world thing, unified across documents via aliases.
- **Claim–evidence contract:** every expert claim must carry the specific evidence IDs
  that support it, validated against the retrieval set. Blanket stamping is a bug.
- **Evidence gate:** ship / downgrade / refuse / surface-conflict. Conflicting evidence
  is shown to the user as a conflict with both sources — never averaged away.
- **Quality strip:** per-answer UI showing confidence, evidence counts, timeliness
  (freshness + temporal coverage), and conflicts.

## Code conventions
- Swift 6 strict concurrency; actors and Sendable as already practiced in the codebase.
- No `try!`, no `fatalError` in non-UI layers (currently true — keep it true).
- Errors are logged through AtlasLog (OSLog) in every catch block.
- Match the existing raw sqlite3 C-API style in repositories (bind/step/finalize,
  throw on step failure). Do not introduce an ORM or wrapper library.

## Forbidden without explicit instruction in a task
- Adding third-party dependencies (tasks state their allowed exceptions explicitly).
- Renaming existing types, files, schemes, or directories.
- Refactoring code outside the current task's listed files.
- "Fixing" intentional stubs: MLX/LlamaCpp/Cloud providers, legacy DOC/XLS/PPT/MSG/PST
  loaders, iOS shims. They are tracked elsewhere; leave them.
- Removing or weakening the PrivacyGate, the grep guard, or sandbox entitlements.

## Working protocol per session
1. Read this file, then the single task assigned (e.g. "Do T3").
2. Open and read every file the task lists BEFORE editing.
3. State a short plan, then implement with small, reviewable diffs.
4. Run the build & verify ritual + the task's acceptance checks.
5. Commit `T<n>: <title>`. Report what changed and what was verified. Stop.
If a task spec conflicts with reality in the code, stop and report the conflict
instead of improvising a resolution.
