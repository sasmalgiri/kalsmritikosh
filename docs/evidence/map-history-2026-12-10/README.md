# Map history and the audit trail — evidence (2026-12-10)

Owner request (verbatim): "also there should be a map change view , now think like this suppose a case as it progress the map
update. so , if we dont presearve all the versions like git we cant track what whappen , where we lost track etc. also we need
each case inner workflow to be saved as well so user can later manipulate them , also check if audit trail is working or not".
This work covers the map version history, the change view, "Where track was lost" and the audit-trail gaps. The saved, reusable
case workflow is a separate later task and was not built.

Base: `investigations-next` at 8d4c0d1f. Schema v231. Built and tested off-screen in the test host only (the app was never
launched; no owner ledger, preference or container was touched).

## What the picture shows

`map-history-diff.png` (860 × 620 px, the real case-map canvas drawn off-screen by `CaseMapVersionRenderTests.diffOnTheMap`).
The investigator's walked case ("Was the supplier paid twice for invoice INV-2041?") got a first version; then a burst of work —
a question added ("Who approved the second payment?"), the line from Vikram Rao to the first question withdrawn, the note
"Ask the bank for the April statement" retracted, the first question decided, two cards (Asha Rao and the task) moved — and a
second version, recorded by itself (`recordAutomaticIfChanged`), naming the first as its parent. The second version is open
read-only with "Show what changed" from the version before:

- green outline and "Added" on the new question (and a green band under its line to the case);
- red dashed ghost line where the Vikram Rao line was, and a faded red dashed "Withdrawn" ghost card where the note was;
- amber outline and "Changed" on the decided question (its hover card says what changed);
- grey dashed outlines on the two moved cards, with a faint dashed arrow from a dot where each card was;
- the legend (bottom right) with the counts: Added 2, Withdrawn 2, Changed 1, Moved 2, and "Hide changes".

Measured on the picture (`map-history-diff.txt`): green pixels 363, red 765, amber 320 (sampled every other pixel). The version's
trigger reads "1 link withdrawn, 2 questions recorded or decided, 2 cards moved, 1 other case log entry".

What is weak in the picture, said plainly: the moved cards' grey dashed outline looks like the dashed outline of a collapsed
group card ("Events — 3", "Evidence —" in the same picture), and the "where it was" arrows are faint by design and easy to miss;
the two version labels read the same minute because both versions were recorded within one test second.

## Version sizes (`version-sizes.txt`)

Full JSON per version is kept (no deltas):

- investigator's walked case: 18 items and 18 lines → 22.8 KB of content, 1.4–1.6 KB of manifest, about 120 bytes of trigger;
- synthetic case: 4 items and 2 lines → 4.0 KB; with 300 more notes and chronology entries (304 items, 152 lines) → 293 KB,
  about 640 bytes per item or line.

A version is recorded only after a burst of work has been quiet for 45 seconds (or when the map closes, another case opens, the
screen locks or the app goes to the background), and only when the case's records or its card places changed. A 450-item case
with twenty bursts a day would add roughly 6 MB a day to the encrypted ledger. That is modest today; deltas were not built. If
cases grow to thousands of items with many bursts a day, storing the change against the parent is the next step (the parent is
already recorded on every version).

## What was built

1. Every change is a version (git-like)
   - `case_map_layout_events` (v231, append-only): every move, pin, unpin, arrange, reset, restore and undo of a card, with where
     it went and where it was, who and when, one batch per gesture. `savePlacements` writes it (kind inferred or named),
     `resetLayout` logs every place it forgets before deleting it, the app's own first placement of a new card is logged as
     "placed by the app".
   - A version is recorded whenever the case changed since its newest version — its records (the revision fence) or its card
     places (the layout log's mark) — coalesced by `CaseVersionScheduler` (45 s quiet, flushed on map close, case switch, screen
     lock, app background or quit). No longer once a day. Manual and milestone kinds stay.
   - Each version stores `parent_id` (a chain), `trigger_json` (counts and who, never a record's wording: links drawn, revised
     and withdrawn; questions; review decisions; documents admitted or excluded; Auto-fill records by kind and undos; dismissed
     and restored lines; cards moved, arranged, pinned, placed, reset, restored, undone; other case log entries),
     `version_digest` and `layout_mark`, all fixed once written.
2. The change view ("Changes over time", the header button that was "History")
   - "Every version": each version by day with what made it and who; "Open (read-only)", "Show changes on the map", "Compare",
     "Compare with current" (the text comparison now lists cards moved, pinned or forgotten as "Moved on the map").
   - On the map, while a version is open: "Earlier version" / "Later version" (⌥⌘← / ⌥⌘→) and a slider over all versions, the
     line "date · kind · who · what made it", "Show what changed" from "the version before" or "this version to now", "Put the
     cards back as they were" (a new layout batch, recorded at once as a new version naming its source; Undo on the live case puts
     the cards back), "Save this version as a view" (the Overview hiding what the version did not have). Changes from a version
     to now stay drawn on the live map with a "Hide changes" bar.
   - "Where track was lost": a question with no new evidence, link or decision for 14 days or more while 3 or more other versions
     were recorded; a line withdrawn with nothing linking its two items again; an item gone from the map and still gone; a
     document that changed or became unreadable under an item still waiting for review in the latest version; a decision reversed
     (confirmed → dismissed and the like); a stretch of more than 21 days with no version; items hidden in a view (a view setting,
     not versioned — said so). Each opens the version where it starts. No percentages, no certainty.
   - "What changed" feed: cards moved (one entry per gesture), saved views, versions recorded (listed, not counted as changes to
     the case — the older rule that layout is not a case change is kept), dismissed or restored automatic lines, Auto-fill runs and
     undos, automation setting changes (counted).
3. Audit trail
   - Sealed as their own chain events: a map link's withdrawal (so a revision too: its new link is sealed as drawn, the link it
     revises as withdrawn), each version (kind, when, who, fence, scope, parent, trigger digest, content digest, layout mark), each
     layout event, each dismissal or restoring of an automatic line, each finished Auto-fill run and its undo. v231 rebuilds
     `audit_chain` with the four new sources (the v215 tombstone triggers dropped first and made again, with the four new sealed
     tables); a case or person erasure tombstones these rows, and `AuditChainTombstones` also tombstones the derived events (a
     link's withdrawal, a run's undo), so an erasure still verifies.
   - `audit_chain` is append-only itself: UPDATE always refused; DELETE refused except while a full erase holds its marker. Case
     and person erasures never delete seals (they leave tombstones); key rotation only adds retired keys — both keep working
     (ALCOAGroup3Tests and ALCOAGroup4Tests pass).
   - Audit screen: seal and verify failures are shown with their reason (no more `try?`); a part of the trail that cannot be read
     is named; the case log and the maps' own events (links drawn and withdrawn, cards moved, dismissed lines, versions) are listed
     with their case; "Check this case's record" seals, verifies the whole chain and says how many of the case's events are sealed,
     how many wait for the next seal, whether any changed after sealing, and whether anything was removed (a removed event no longer
     says which case it belonged to, so it is reported as "this case or another one").
   - Sealing soon: after a change made in a case (a case-file write, a map write, a recorded version) the chain is sealed within
     five seconds, debounced (`AuditChainService.sealSoon`); the ten-minute pass stays as the safety net.
4. Help: "Changes over time: every version of the case map", "See on the map what changed between two versions", "Where track
   was lost", "Check one case's record in the audit trail"; control help for the new buttons; the Smart Map Guide step renamed.
   docs/USER_MANUAL.md, docs/HELP_COVERAGE_MATRIX.md and docs/BEGINNER_GUIDE.md regenerated with scripts/help-docs-from-console.py
   from the renderings HelpRegistryTests attached to the run.

## Where the code differs from the brief, and why

- The brief said "include layout in the fingerprint". The revision fence is also what approved outputs and briefs are checked
  against: putting card places in it would have made every approved report stale whenever a card was dragged. The version
  decision uses the fence and, beside it, the layout log's mark (stored on each version as `layout_mark`); the fence itself is
  unchanged.
- The brief listed "case_map_layout" positions as overwritten in place: they still are; the history lives in the new log.
- Versions recorded before v231 have no digest in their seal (their content was never fixed apart from what a person erasure may
  clear), and no parent or trigger; the change view shows "What made it was not recorded (an earlier version)".
- Auto-fill runs are sealed with a digest of their summary, not of their items: a person erasure may remove item rows, which would
  otherwise read as a broken chain.
- The "What changed" feed lists cards moved, saved views and versions but does not count them as new changes (SmartMapS6
  CHANGE-01 keeps "layout never reaches the feed" as a case change); dismissals, Auto-fill and automation are counted.

## Tests (Swift Testing, this run's counts)

New suites: CaseMapVersionHistoryTests 6/6, CaseMapAuditTrailTests 4/4, CaseMapVersionRenderTests 2/2 (picture above).

On the final build (`build-for-testing` once, then `test-without-building`):

- run A (39 suites: the new ones, LovableProgramTests, HelpRegistryTests, CaseHistoryTests, SmartMapS17Tests and the suites
  touching the changed types — base-case journeys, frames, links, backup, deep dives 2 and 5, S7, S10–S12, S15, S16, S18, the
  map-story suites, SEC-07, team folder, unified path round 2, partial rows): 301 passed, 0 failed, 2 skipped (S17's two
  long-running measurements, skipped by the suite itself);
- run B (33 suites: CaseActionSealTests, ALCOAGroup1–4, SmartMapS5Time/Reason, CaseChangeFeedTests, CaseMapRecoveryTests,
  GovernanceEventsTests, ConformanceBundle/Level1/Level2/Persistence, WorkProductHandoffModelTests, CaseMapRepositoryTests,
  CaseMapUndoTests, CaseMapLinkMigrationV229/V230Tests, CaseMapDrawStoryTests, CaseMapWorkspaceTests, CaseMapProjectionTests,
  CaseMapStoryRenderTests, SmartMapS9Tests, GUIWalkFixes20261210Tests, SmartMapS6Change/People, CaseChangeNewKindsTests,
  AutoFillTests, CaseErasureTests, MigrationMatrixTests, AuditChainTests, PhaseDTests): 295 passed, 0 failed.

AcceptanceLedgerBootTests (`.timeLimit(.minutes(5))`) hit its limit twice when it ran inside these 30-suite parallel batches
(the expiry restarts the test host and drops the tests in flight, so those batches were run again without it — run B above);
it passed alone (2 s) and beside CaseMapStoryRenderTests (6 s). Its boot shares nothing with this change except the v231
migration, which every other suite runs. Whether it also times out in such batches without this change was not measured.

`bash ci/guards/run-all.sh` ends "All architecture guards clean"; the model-name grep over Experts/Brain/Knowledge/Retrieval/
Ingestion still finds 25 lines (unchanged).

## Not done

- No payload deltas (sizes above).
- No GUI walk of the change view on screen (the brief forbade launching the app); the picture is the off-screen canvas.
- The saved, reusable case workflow (the owner's third point) — a separate later task.
