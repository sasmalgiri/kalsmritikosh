# 3D map editing, full screen and touch — built and checked 2026-12-17 (agent, not a person)

Owner 2026-12-17: build before release — Mac: full screen (own window, Esc), the record menu (Focus, Trace, Open source,
Pin, Hide, Add note, Mark disputed, Link to…), long-press to pick a record up and move it (2D moves too), drag a record
onto another to open the link editor; iPhone/iPad: full screen (iPad added) and a long-press menu with Focus, Trace,
Open source, Open record — phone editing in a later release. Notes and disputes use existing paths (no schema change):
a case note whose reference names the record (`record:<key>` / `disputed:<key>`), a hand-drawn line revised to
"doubtful".

## What was built

- Shared 3D core (SyncCore): hold / carry / release / secondary-click in the one gesture machine; the screen ray and the
  drop placement on the record's own depth lane (the exact inverse of the projection); the drop target; the record menu
  panel and the carried-record marker; host-supplied menu entries, also as VoiceOver actions and in the List; a host
  Home ("framing") that Fit returns to.
- Mac: the menu entries and their writes through the 2D map's audited paths (move, pin, hide, link editor; case notes;
  `reviseLink` to doubtful); "Disputed" on a disputed record; a 3D move turned back into the 2D position (one layout,
  Undo); refusals with the reason in a recorded state and a closed case; the 3D map in its own full-screen window.
- iPhone/iPad: the long-press menu; iPad opens the map full screen (Done); iPhone hides the tab bar under the map; the
  map opens framed on all the case's records.
- Found and fixed on the simulator (older than this work): Back from any page pushed inside a case skipped the case on
  iPhone (each case now has its own navigation stack); a tap on a record's picture never selected it on iPhone (the
  pick was asked of a hidden zero-sized copy of the surface; the touched surface now claims it).

## Checks

| Check | Result |
|---|---|
| New and touching suites (Mac host) | SpatialArrange 7, MacSpatialEditing 4, the 3D suites 61/61; the 91 suites touching the changed types: 638 passed, 0 failed (BaseCaseJourney: its known expected failure; it timed out once under simulator load and passed on the re-run) |
| iOS simulator (iPhone 18 Pro, iOS 27) | SpatialGlyphPickTests 2/2 on the simulator; on screen: menu on a label and on a picture, Focus, Open record and Back, tab bar hidden and restored, all records framed at open and after Fit, every record picture selects (`DeviceInteraction` sessions, agent-driven) |
| Mac on-screen walk (`scripts/3d/mac-edit-walk.sh`, final run `mac/walk-7-final-log.txt`) | 23 passed, 1 failed: menu with all eight entries, note and dispute drawn beside the record and "Disputed" on it, long press opens the menu, a record dropped on another opens the link editor (a pair that cannot be linked is refused with the map's words), full screen in its own window, Esc back. The failed check compares screenshots before and after a move; in that run the record had already been moved during the link step, so the two were alike — the screenshot shows the record at the drop point and Undo enabled; the same step passed in `mac/walk-3-log.txt` |
| iPad on screen (iPad Pro 13-inch, iOS 27; agent-driven, later the same night) | 6/6: the map opens full screen over the whole display with Done and the inspector beside it; all records framed, Fit brings them back; a glyph tap selects and the inspector shows it; the long-press menu (Focus, Trace, Open source, Open record, close) and Open record → the request, Back to the map; Done returns to the case; landscape and back stay full screen, not clipped |
| Localization | 29 Mac and 3 phone strings in all ten languages (machine drafts, needs_review); `l10n.py check` 0 problems |

## Not done / open

- Real iPhone/iPad devices (owner).
- iPad: the orbit-axis badge sits partly under the Fit and View buttons (minor).
- Found on the way, not changed (outside the map): on iPad a second request added in the Requests sheet was not saved in one run (the case log shows only the first); to look at separately.
- On iPhone the open menu can cover the record's own label; a record's label sits close to the screen edge in the
  framing (≈5 pt).
- The New case sheet on iPhone/iPad does not say that a country is required before Create (found on the way; not changed).
