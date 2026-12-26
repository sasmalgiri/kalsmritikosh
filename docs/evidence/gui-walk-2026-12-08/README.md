# GUI walk 2026-12-08 — the real app on the owner's Mac

The app was started with `--ui-test --acceptance-case` (a throwaway ledger and folder; the owner's preferences saved and
put back) and, for the paid steps, `--ui-walk-simulated-plan=aiIncluded` (a simulated plan: nothing is sent or bought).
It was driven with keystrokes and clicks and photographed with `screencapture`. The screen is a 1470 × 956 pt laptop.
Pictures are cropped to the app window.

| Picture | What it shows |
|---|---|
| `01-first-launch.png` | Before the fix: the window was 1,909 pt tall, the profession chooser's Save and Later below the screen |
| `04-relaunch-fixed.png` | After the fix: the window fits (847 pt), the whole chooser shows, the "See plans" strip only (no paywall) |
| `06-saved.png` | Lawyer chosen: "Start a matter", "Matters", "YOUR WORK · Lawyer or litigation support", the lawyer's task cards |
| `23-outputs.png` | Outputs after the fix: the header and the four tabs are visible (they were drawn under the toolbar) |
| `32-read-with-plan.png` | Evidence ▸ Read all folders: 10 read, 9 ready to cite, the one unreadable scan under Needs attention |
| `41-matter-opened.png` | New matter created and opened at once: back to "Matters", the lawyer template's tasks on the map |
| `42-everything-else.png` | Everything else: the lawyer's everyday tools first, the full list in everyday names |

## Found and fixed

1. **The window was taller than the screen** (1,909 pt on 956 pt). The chooser sheet had no largest height; this
   morning's clamp change (0e1597e3) took SwiftUI's inflated `contentMinSize` as its floor, so the window was never fitted;
   Outputs was not pinned to the viewport. Now: the sheet is capped (`maxHeight: 680`), the clamp's floor is the size the
   root content asks for (1040 × 640) and it does not fight a window pushed straight back (the CI loop), and every detail
   screen is pinned (`ViewportPinned { detailStack }`).
2. **Outputs' header and tabs were drawn under the toolbar** — the same cause; fixed by the pinning. Its Export button,
   cut to "…or docu…", is on its own row.
3. **Create matter hung**: the sheet waited for the answer to macOS's notification prompt before closing (ten minutes,
   unanswered in the corner). Reminders are now scheduled without being awaited (`CaseReminders.scheduleSoon`).
4. **The window title said "Cases" over "Matters"** — the Cases screen set its own title, and the window did not watch the
   chosen profession. Both now follow it at once.
5. **New matter's sheet said "case"** ("the question the case is to answer", "New workspace for this case") — now the
   person's word.
6. Outputs' empty state pointed to "the Ask tab", which no longer exists — now "Search ▸ Ask a question".

Pinned by `PersonaWalkShellTests.guiWalkFixes`.

## Later the same day (b57f2311 and after)

7. The case map's nine header controls wrap onto a second line (were cut to "What…", "Hist…", "Next…").
8. The sidebar's reading panel counts in everyday words (Opened, Passages, Searchable, Names, Dates, Links).
9. The map's menus use the person's word: "Search this matter" / "Matter tools" (investigators keep "Search this case" /
   "Case tools", the names Help quotes).
10. Settings' self-check badge no longer says "passed" beside "13/16": it says "No blocking problem · 3 minor checks to
    look at · 13 of 16 passed".
11. Settings ▸ Online seen: Private / Online (your own key), with the plain line that Private sends nothing.

The window can be resized by hand (846, 840, 800 and 600 pt all held once the chooser sheet was closed).

## Automatic walk (no Automation Mode needed)

`bash scripts/gui-walk.sh` drives the same four journeys as KalsmritikoshUITests through System Events (which needs no
password, unlike XCTest's Automation Mode), checks each step and keeps window-only screenshots. Run 2026-12-08 20:27:
**16 of 16 checks passed** — the window fits; the profession chooser shows with no whole-window paywall; the lawyer card is
chosen by its identifier; ⌘1–⌘4 open Matters, Evidence, Search and Outputs; New case… opens, Create closes it within 10 s and
the case opens under its question; ⌘9 opens Settings and its Online group opens with "Everything happens on this Mac".
Pictures in `automatic/`.

Writing it found two more VoiceOver gaps, now fixed: the nine profession cards and Settings' group headers reached macOS
accessibility with no name (VoiceOver read "button"); they now carry the profession / group name, a hint and an identifier.

## Part 2 — first fifteen minutes, output routes, acceptance case (2026-12-09)

`scripts/gui-walk-l1.sh` (AGENT walk): Read all folders → case from its question → Add documents → Ask about this case (cited
answer) → case report PDF saved in 83 s; 15 file/clipboard/print routes; the acceptance case's steps. 42 passed, 4 failed (one
defect: the Export timeline… receipt cannot be written in the sandbox), 2 stated AI-off limits. See `l1-and-routes/README.md`,
`release/approvals/acceptance-case-ui.md` and `release/approvals/output-routes.md`.

## Still open

- XCTest's own UI tests (KalsmritikoshUITests) still need macOS Automation Mode, which needs the owner's password once
  (`sudo automationmodetool enable-automationmode-without-authentication`); the automatic walk above covers the same
  journeys meanwhile.
- The live accuracy run: the 4 December test key file is gone and the bench key is revoked (HTTP 401, nothing spent).
