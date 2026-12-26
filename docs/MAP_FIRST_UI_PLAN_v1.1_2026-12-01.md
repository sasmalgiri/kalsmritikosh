# Map-first UI — plan for version 1.1 (owner decision 2026-12-01)

**Decision (owner, 2026-12-01): option A.** Version 1.0 ships as frozen (candidate 024fc302, schema v224). The map-first
redesign is version 1.1, built after 1.0 is submitted. Nothing in this plan changes the 1.0 candidate.

**Owner's vision:** the map is the centre of the app from its first page. As a case progresses, the map tracks and shows
every path, every development and every status of the case. Everything the person needs about the case can be seen from
the map.

## 0. What exists today (survey 2026-12-01) and what is missing

Already built (smart map M1–M9, slices S1–S17; 357 of 473 rows verified by tests, `docs/SMART_MAP_COMPLETION_MATRIX.md`):

- **Where it shows:** opening a case opens its living map in the window's centre (`CaseMapWorkspaceView`, "Case maps" on by
  default since 2026-11-15).
- **Items and links:** 12 item kinds (question, person, event, evidence, statement, hypothesis, contradiction, action, finding,
  note, group, money) and about 25 link kinds in 6 families. Each link carries its sources, its asserter (investigator, rule or
  model) and its review state.
- **Views:** Overview, Questions, People, Evidence, Money, Chronology, Work, Findings, Changes.
- **Over time:** dated checkpoints you can open and compare with now; "what changed since you last looked"; a readiness panel
  of work states (no percentages).
- **Layout and scale:** stable, identity-based layout; any item opens as its own focused frame; 400 items drawn at once, with
  visible-area culling (about 55k items load in about 6 s).
- **The work engine:** the mother case and its child actions (S8, `CaseActionWork.swift`): contracts, assignment rules,
  lifecycle, separate review and outcome values, parent rollup, reopen when a source changes.

Missing against the vision:

| # | Gap |
|---|---|
| G1 | The app opens on Home. There is no map across all cases. |
| G2 | AI answers, the second AI check, page readings and background jobs are not on the map. |
| G3 | The case's growth is not drawn as a path. There are checkpoints, but no replay or trail. |
| G4 | Cards are plain grey with small status symbols; nothing stands out (blocked, conflict, new, done). |
| G5 | The mother/child work progress, deadlines and owners are not a live layer on the map. |

## 1. The design

```
┌──────────────────────────────────────────────────────────────────────────────┐
│  ◀ ▶  Portfolio ▸ Case: Vantage Quay escrow            [Search]  [Activity ●3] │  ← glass toolbar
├────────┬─────────────────────────────────────────────────────────┬───────────┤
│ Layers │                                                         │ Inspector │
│ ☑ Facts│        ( Q: Were the deposits intact? )                 │  (glass)  │
│ ☑ Work │          /        |          \                          │ selected  │
│ ☑ AI   │   [Ledger]──▶[€500k back]──▶(Conflict!)                 │ item:     │
│ ☐ Money│        \           |                                    │ sources,  │
│ ☐ Team │      [Action: reconcile] ●blocked → owner C.Walsh       │ history,  │
│        │                     \                                   │ checks,   │
│ Views  │          [AI answer ✓ second check agrees]              │ actions   │
│        │                                                         │           │
├────────┴─────────────────────────────────────────────────────────┴───────────┤
│  ◀────●──────────────────────────────── timeline: 3 Jun … today ──────────▶  │  ← path scrubber
│  Ask about this case …                                              [Ask]    │
└──────────────────────────────────────────────────────────────────────────────┘
```

### Phase 1: the map is home (G1)

- **Portfolio map on launch:** every case is one node showing its stage, open questions, conflicts, blocked work, new
  documents and its last change. Cases are grouped by client, matter or status, chosen by the person; they are never
  auto-moved.
- **Zoom in:** clicking a case zooms into its own map (the existing workspace). Back zooms out. The breadcrumb reads
  Portfolio ▸ Case ▸ Focus.
- **Home becomes a panel:** the current Home content (getting started, AI setup, recent) moves to a side panel of the
  portfolio. Nothing is removed.
- **Ask at the bottom:** a question asked on the map attaches its answer to the question's node.

### Phase 2: everything lives on the map (G2, G5)

- **AI layer:** each answer is a node on its question, with live badges: the second check running, agrees, decided or
  differs; page readings "reading 12 of 40 pages". The data comes from `AnswerCheckCenter`, `BackgroundActivity` and
  `answer_checks` / `ai_page_readings`.
- **Work layer:** the mother case and its child actions as a live tree on the map: owner, target or external date (with the
  authority that sets it), blocked reason and remedy, review state, outcome. The parent shows the ACTION-10 rollup.
- **Activity:** a running job highlights the item it works on. The toolbar's activity count opens the list.
- **Layers panel:** Facts / Work / AI / Money / Team toggles. Their state is saved per case, and they never change on their
  own.

### Phase 3: the case's path (G3)

- **Timeline scrubber:** dragging back in time shows the map as it was on that day: only the evidence known by then (the
  past-checkpoint rule, plan line 437). Play replays the growth.
- **Trail lines:** the chain from a document to a fact, finding, action and result, shown on demand for a selected item
  ("how did we get here").
- **Change pulses:** what changed since the last visit is marked until it has been seen.

### Phase 4: the new look (G4)

- **Status shown by colour, shape and icon together, never colour alone:** conflict (red, notched), blocked (amber, bar),
  new (blue, dot), done (green, check), stale (grey, dashed), AI-made and not yet reviewed (violet, sparkle outline).
- **Liquid Glass on the chrome only** (toolbar, layers panel, inspector, Ask bar, scrubber), never on map items. Apple's
  guidance is to limit glass effects on screen, and the map can show 400 items. The glass groups go in one
  `GlassEffectContainer` so they morph together. Liquid Glass (`glassEffect`, `GlassEffectContainer`, `.buttonStyle(.glass)`)
  needs macOS 26; the app supports macOS 15.6 and later, so `if #available(macOS 26, *)` falls back to the current
  material look.
- **Motion:** smooth zoom between portfolio, case and focus; dimming outside the focus; respects Reduce Motion and Reduce
  Transparency.

## 2. Rules that do not change

- **One ledger, no second store:** every map item still names its canonical record. The portfolio reads the same
  repositories.
- **Provenance, review, reliability and truth stay separate values:** no single "score" badge.
- **The map reads, it never sends:** opening, panning, scrubbing or switching layers sends nothing anywhere. AI work starts
  only from the person's action, under the case's consent.
- **Accessibility:** every map view keeps its equivalent list (the same filters, selection and inspector); VoiceOver order
  follows the list.
- **Performance budget:** portfolio first paint under 1 s for 200 cases; case maps keep today's budgets
  (`CaseMapPerfHarnessTests`).

## 3. Build order and checks

| Step | What | Check |
|---|---|---|
| 1 | Screen sketches (static mockups in SwiftUI previews) | owner approves the look |
| 2 | Portfolio projection (pure, like `CaseMapProjection`) + portfolio canvas + zoom into a case | unit + render tests, perf |
| 3 | AI layer + activity badges | unit tests on the projection; GUI walk |
| 4 | Work layer from S8 | rollup tests; GUI walk |
| 5 | Timeline scrubber + trail lines | past-checkpoint rule tests (no later evidence) |
| 6 | New status style + Liquid Glass chrome with the macOS 15 fallback | render tests both ways; accessibility |
| 7 | Help, onboarding, App Store screenshots for 1.1 | owner |

Each step ships behind a "Map-first (preview)" switch until step 6 is accepted. Then it becomes the default.

## 4. Open questions for the owner

1. Portfolio grouping default: by status, by client or by recent activity?
2. Should the timeline scrubber be on every case, or only once a case has history (for example 2+ checkpoints)?
3. Team cases: show each member's live presence on the map (who is looking at what)? This needs the 1.x team server, which
   is not built.
