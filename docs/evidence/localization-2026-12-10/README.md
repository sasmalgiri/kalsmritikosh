# CS3 part A — the case workspace in five languages (off-screen renders, 2026-12-10)

Owner instructions 2026-12-10: Language and Country §5.5 ("Inspect representative Mac layouts under long German labels,
Devanagari and CJK, at larger text sizes and with VoiceOver"); Deep Engineering §8.4 step 4.

**What these are.** Off-screen renders made by `LocalizationLayoutRenderTests.workspaceAndInspector` in the unit-test host
(Debug build, `investigations-next`), exported from the result bundle with `xcrun xcresulttool export attachments`. Not a
signed build, not a launched app, not a real-pointer walk, not VoiceOver.

**The case.** A synthetic lawyer's matter ("Was the supplier paid twice for invoice INV-2041?") with two documents, two
people, an issue, chronology entries, an exhibit, a task and a bank statement, on a temporary ledger; its professional
context is the owner's pilot example (Lawyer · Litigation · India, IN-DL, High Court of Delhi · General workflow).

**How the language is set.** SwiftUI's `\.locale` for the texts written in the views, and the task-local
`L10n.withLanguage(_:)` for the words the models build (shell words, the context line, map kinds, lanes, states). The case
map is read inside that scope. In the app the language comes from the person's choice at launch; there is no live switch.

| File | What it shows |
|---|---|
| `cs3-workspace-<lang>-<variant>.png` | The case window: back button with the profession's list name, the context line, the case buttons, the Case map / Case sections switch |
| `cs3-inspector-<lang>-<variant>.png` | The case map workspace with an item selected: title row with stage chip and toolbar, view strip, presentation picker, breadcrumb, layout picker and its explanation, the map's lanes and cards, the inspector, the footer |

Languages: `en`, `de` (long labels), `hi` (Devanagari), `zh-Hans`, `zh-Hant`. Variants: `default` (1,100 × 720 points, the
size recorded in the 2026-12-10 GUI walk), `larger` (the same at Dynamic Type `xxxLarge`), `narrow` (900 × 720).

## What I saw (I looked at every language; the descriptions below are of the pictures as committed)

1. **The words follow the language.** In `de`, `hi`, `zh-Hans` and `zh-Hant` the back button, the context line, the case
   buttons, the switch, the stage chip, the view strip, the presentation picker (Karte / Liste / Tabelle / Zeitleiste…), the
   breadcrumb, the layout picker and its explanation, the lane titles and empty slots, the card kind words, the inspector's
   headings and actions, and the footer's buttons are in that language. The case's own words stay literal: its title, the
   document names, "INR 10,000.00", "INV-2041", "IN-DL" and "High Court of Delhi".
2. **One truncation fixed.** In the first German render the title row cut "Geschichte des Mandats zeichnen" (Draw the
   matter's story) mid-word ("Geschichte des Mandat…"). The two folded header buttons now keep their whole words or, when
   the row has no room, show their icons only (VoiceOver still reads the words) — `CaseMapWorkspaceView.header`,
   `ViewThatFits`. In the committed pictures English, Hindi and both Chinese scripts keep the words at 1,100 points and
   German shows the icons; at 900 points every language shows the icons. The case title keeps one line and shows the
   whole title on hover.
3. **Devanagari and CJK** draw without clipped ascenders or overlapping lines in the header rows, the inspector and the
   footer; the Hindi context line and buttons are shorter than the German ones.
4. **Long German labels** fit in the case buttons row ("Beweismittel des Mandats durchsuchen", "Zu diesem Mandat fragen").
   The view strip scrolls (its arrows were already there) and shows fewer tabs in German and at 900 points.
5. **The footer's count line** ("15 shown — 15 on the case map; N administrative records …") is cut with an ellipsis at
   900 points in every language, English included. Layout work on this row belongs to CS6.
6. **Still English inside the map in other languages** (CS3 part B): the cards' second lines built from the records
   ("Payment (money out)", "Receipt (money in)"), "Record: allegation …" in the inspector, the "administrative records …
   listed under Coverage" part of the footer, and the profession-specific card words (in other languages the card shows
   the translated kind word instead).

## Honest limits

- **Larger text did not change anything.** The `larger` pictures are the same as `default` apart from a few pixels of a
  moving line: on macOS, SwiftUI's text styles did not follow `dynamicTypeSize` in these renders. Larger text on a Mac
  (System Settings ▸ Accessibility ▸ Display ▸ Text size) must be checked in the signed-build walk (CS6). The `narrow`
  variant is what puts the long labels under pressure here.
- **The workspace pictures show the map still loading.** The case window's own map loader runs on the main actor, which the
  language-scoped render holds while it turns the run loop, so the map area of `cs3-workspace-*` is a spinner. The same map
  (with its toolbar, footer and inspector) is in `cs3-inspector-*`, drawn from a model loaded the way the window loads it.
- **Hover card.** No picture shows a hover card; its line names are translated (`map.card.*`) and its texts come from the
  same records as the inspector.
- **VoiceOver** was not run. The spoken row label is a translated phrase per concept (`noun.<concept>.spoken`); icon-only
  buttons keep their text labels.
- **Translations are machine drafts** awaiting a native professional reviewer.
