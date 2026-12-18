# Response to the release gap assessment of 1f44cd81 (18 December 2026)

Agent (Claude), 2026-12-18. Source: `Kalsmritikosh_Release_Gaps_1f44cd81.md` (owner's reviewer). Product changes for it:
`c64004ab` (release checker), `2dea442a` (Evidence and table), `064aa14e` (3D Mac/phone parity), `f009b54e` (case
workspace and search). The candidate to freeze is the last product commit, `f009b54e`; its verification is recorded in
`docs/RELEASE_CANDIDATE.md` and `release/approvals/` once CI and the walks finish.

## §1 The map design versus the shipped experience

| Item | Done | Not done / why |
|---|---|---|
| 1.1 Reconcile `CaseMap.patch` (CaseMapUI.zip) | — | **The package is not on this Mac** (only the assessment's `.md` is in Downloads). Its stated goals were implemented directly on the current source instead (1.2), keeping the appearance-aware canvas, scene identity, High detail switch, identifiers, permissions and gestures. If the patch has parts beyond those goals, send the ZIP. |
| 1.2 Map working area | The details column appears only with a selection (the map takes the full width otherwise); the 3D how-to line no longer covers the map — it is a "?" popover beside the camera controls with the keyboard commands; scope and unreadable counts stay visible; full title and source on selection (inspector, unchanged). | Camera actions were already one group; the case header's actions (≈20) are not regrouped — a larger redesign needing a decision on which actions move into menus. |
| 1.3 Mac vs mobile mapping | Tested and documented (`docs/3d/ADAPTIVE_3D.md`): the Mac draws **no** reversal or statement model, because its money records name no original payment and no authoritative statement type exists (a file name is not used). Missing/changed source → caution, no model. Open source of P-42 and R-19 lands on each record's own passage (Mac) and on the statement evidence (phone). | Phone: Open source of a citation opens the whole statement, not the cited page. Mac: a money record from a superseded document version stays "established" (shows the coins, not the caution marker) — a projection change, listed for the next round. |
| 1.4 UI decisions | One reading summary (files · read · partly read · could not be read; "Ready" only when nothing failed); the table's state split into Status and Note, the empty Date column hidden; page headers = sidebar names (Review, Help, Saved answers); one search field (the sidebar "Jump to…" and the ⌘K chip removed; the toolbar palette button is "Go to"). | Profession-specific plain-language help per term; iPad top tabs; mobile Settings location; the populated phone map with long labels and large text (checked separately below if the simulator walk runs). |
| 1.5 High detail and devices | Unchanged: opt-in switch, fixed 4× antialiasing documented. | Physical-device measurements (66 rows) — owner devices. |

## §2 Outstanding work on the chosen build

| Order | Agent part | Owner / tester part |
|---|---|---|
| 1 Freeze and verify | CI, GUI walks (consent, acceptance, routes, 3D editing, High detail), simulation journeys, privacy note, candidate packet — on `f009b54e` | — |
| 2 Output routes | Re-run of the routes walk on this build | Routes 18, 24, 25, 41 by a person; DEVONthink fallback read-back in an isolated profile; 2D drag-to-link with a real mouse and trackpad |
| 3 Archives | — | Signed Mac and iOS archives, uploads, privacy/support pages, products, reviewer fixtures, encryption answers, TestFlight installs |
| 4 Devices | — | D01–D08, the nine personas end to end on Distribution |
| 5 Billing | Simulated plans 26/26 (67bf9f87) | Sandbox trial, purchase, restore, refund, grace; SHIP-13 on the real plan |
| 6 Decision | Release check on the final SHA | The publisher's submission decision |

Country conventions: covered by `CaseConventionsTests` (India, US, Germany, Japan, Brazil, unspecified; the amount keeps
its own currency) and `CaseTerminologyTests` (the twelve countries; a country outside the glossary keeps the neutral
word; another display language shows the official term in brackets). Issued reports are not re-drawn.

## §3 The checker

Both false passes reproduced by the reviewer are closed (`c64004ab`): a current "82 passed, 2 failed" is OPEN unless an
exact `Accepted failures: 2 — <reason>` line; "Status: NOT APPROVED" FAILS. New optional lines `Platform:` and `Counts:`
(passed/total) are validated and their absence warned. 32 checker tests; the gate results of 67bf9f87 are unchanged.
Residual: the packet's shorthand "routes **82/2**" is not parsed as failures (the routes gate is held OPEN by its own
record).

## §4 Earlier findings

As the reviewer states: the iPad request follow-up is a validation case (no lost write); simulation 26/26 and 3D editing
24/24 belong to 67bf9f87; the acceptance walk's two disclosed limits stay disclosed.
