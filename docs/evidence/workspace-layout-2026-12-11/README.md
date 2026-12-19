# CS6 — the case workspace at real window sizes (off-screen pictures, 2026-12-11)

## What these pictures are

- **How they were made.** `KalsmritikoshTests/CaseWorkspaceRenderTests/workspace()` drew them off-screen in Xcode's test host (Debug build, branch `investigations-next`, after commit 7ae4ef59). The method is the one `LocalizationLayoutRenderTests` uses:
  - the app's own `AppState` boots on a temporary ledger;
  - the case is `PersonaWalkCaseTests.makeCase(.investigator)` — "Was the supplier paid twice for invoice INV-2041?", with two documents, two people, a question, chronology, a note, an exhibit, a task and a bank statement with three rows;
  - the case window (`CaseFileView`) is drawn over a model already read, so header, map, details and footer appear together (the CS3 "workspace" pictures showed a map still loading);
  - the window is a borderless one that is never shown; the picture is composited on white.
- **What is set before each picture.** The notice of an "Add documents…" that had one unreadable file (`scan-receipt-unreadable.pdf`); the case's question selected (the details show it); a map notice standing for the walk's alert line.
- **Export.** `xcrun xcresulttool export attachments` from the result bundle.
- **Acting person.** "Ada". No name from this Mac appears.
- **Who has looked at them.** The agent looked at every picture. The first round led to one fix (below).

## The pictures

| File | Window | What to look at |
|---|---|---|
| `cs6-workspace-<lang>-default.png` | 1,100 × 720 pt | One case title and stage (case header). The map's header reads "Case map", with no second title or stage. Context and "Procedure…" share one line. The notice keeps its counts, with "Which files, and why…" beside it. "Find on this map" has its own scope icon. The details' footer shows Close and Link to another item…. The map footer's count line is whole. |
| `cs6-workspace-<lang>-larger.png` | 1,100 × 720 pt, Dynamic Type xxxLarge | Same as default. On macOS, SwiftUI's text styles do not follow the environment's Dynamic Type size (seen in CS3 too), so these are a check that nothing breaks, not a larger-text test. |
| `cs6-workspace-<lang>-narrow.png` | 900 × 720 pt | The CS3A finding: at 900 pt the count line used to be cut in every language. It now has its own line above the commands. In German and Hindi the details' footer wraps onto two lines. |
| `cs6-hovercard-<lang>.png` | 1,100 × 720 pt | The question's card (Space). It fits the map's height and does not reach the footer. |

`<lang>` is `en`, `de`, `hi`, `zh-Hans` or `zh-Hant` — 20 pictures in all.

**Before.**
- `docs/evidence/gui-walk-2026-12-10/ms04-line-drawn.png` (the walk): the title appears three times, the stage twice, the hover card runs over the footer, the notice lists the file and its reason in one long line, and "Bank transfer" and "Bill" are drawn as found names.
- `docs/evidence/localization-2026-12-10/cs3-inspector-*-narrow.png` (CS3): the count line is cut at 900 pt.

## Problems found in the pictures and fixed

1. **The details' footer dropped to icons in German and Hindi.**
   - **Problem:** in a 340 pt column "Schließen" and "Mit anderem Element verknüpfen…" did not fit on one row, so the first version showed icons only.
   - **Fix:** the buttons now keep their words and wrap onto a second line (commit 7ae4ef59).

## Seen and not fixed here (recorded)

- **English inside translated screens.** These words come from records or are outside CS6's strings (CS3 part B, CS3c):
  - the context line's provenance "(from your earlier choice for this case)";
  - the map note "N shown item(s) are outside this area — Fit all brings them in.";
  - the counts' "N administrative records (…) are listed under Coverage, not drawn";
  - the hover card's values ("None recorded", "needs review", "1 structure", the hint);
  - the cards' own titles.
- **The view strip scrolls sideways.** At 900 pt in German the fourth view ("Pers…") sits under the scroll edge. The strip is a horizontal scroll view with Previous/Next, by design.
- **The hover card's material.** Off-screen, the card's material is drawn without blur. It shows the zoom buttons under it where the card sits at the top of the map. On screen the material blurs what is under it.
- **The selected question's card.** It has no source, so the details' footer offers no "Open source" in these pictures. ⌃⌘O is covered by `CaseWorkspaceLinkPathTests/firstSource()`.

## What they are not

- **Not a walk.** No person has used these screens. They were not driven with a real pointer or the keyboard. VoiceOver was not run over them.
- **Not checked with real data.** No practitioner has looked at them, and the owner's ledger was not used.
- **Not a signed build.**
- **Render-tested only.** The layout was drawn and inspected. That is not "UI verified".
