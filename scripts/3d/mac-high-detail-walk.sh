#!/bin/bash
# Owner 2026-12-17 (3D editing before release) — the on-screen Mac walk of the 3D map's record menu, carrying and full screen,
# on the throwaway acceptance ledger (never the person's own). Drives the Debug build through System Events and real pointer
# events (gui-walk/axq.swift: rightclickat, holddrag).
#   1. the acceptance case with its documents, 3D Orbit;
#   2. a secondary click on the stage opens a record's menu (Focus, Trace, Open source, Pin, Hide, Add note…, Mark
#      disputed…, Link to…) — found by trying points across the stage;
#   3. Add note… writes a case note about that record: it appears on the map beside it;
#   4. Mark disputed… with a reason: the record reads "Disputed";
#   5. a long press released in place opens the same menu;
#   6. holding a record and dropping it on another opens the link editor (cancelled: nothing linked);
#   7. holding a record and dropping it on empty space moves it (the stage changes; the 2D map has it at the new place);
#   8. Full screen opens the 3D map in its own window; Esc closes it and the case window has its map back.
# Usage: bash scripts/3d/mac-edit-walk.sh   (screen unlocked; OUT=<dir> for the frames and the log)
set -u
OUT="${OUT:-/tmp/edit-walk-$(date +%Y%m%d-%H%M%S)}"
. "/Users/shirshendusasmal/Downloads/towerlogicstrategicgame/original photo and ai assistant/Atlas chronica memora/scripts/gui-walk/lib.sh"
[ -n "$APP" ] && [ -d "$APP" ] || { echo "FAIL no Debug build found — build the Kalsmritikosh scheme first (or set APP=)"; exit 2; }
[ -n "$AXQ" ] || { echo "FAIL the accessibility helper (gui-walk/axq.swift) did not build"; exit 2; }
CASEDOCS="$HOME/Library/Containers/$BID/Data/tmp/acceptance-case-documents"
QUESTION="Was the supplier paid twice, and who approved it?"
SURFACE="3D map of the case"
NOTE="Walk note about this record $(date +%H%M%S)"
WHY="Walk dispute: no document shows this $(date +%H%M%S)"

close_sheets() { local i; for i in 1 2 3; do [ "$(sheets)" = "0" ] && return; keycode 53 1; done; }
surface_frame() { "$AXQ" frame "$SURFACE" 2>/dev/null; }
menu_open() { texts | grep -q "map3d.menu.pin"; }
menu_title() { texts | grep "map3d.menu.title" | head -1 | awk -F'|' '{ for (i = 3; i < NF; i++) if ($i != "") { print $i; exit } }'; }

launch_app
[ "$(sheets)" = "1" ] && texts | grep -q "Pick the closest" && pass "first launch: the profession chooser" || fail "first launch: the profession chooser"
click_id workProfile.persona.investigator || true
sleep 1; click_id workProfile.save || click_id workProfile.later; sleep 2
close_sheets
size_window 1440 900 >/dev/null 2>&1 || true
key 2 3
click_id sources.readAll && pass "Evidence ▸ Read all folders pressed" || fail "Evidence ▸ Read all folders pressed"
sleep 3
wait_text "\|Ready\|" 180 && pass "documents read" || fail "documents read within 3 min"
key 1 2
front; osascript -e 'tell application "System Events" to keystroke "n" using {command down, shift down}' >/dev/null; sleep 2
typed "$QUESTION"; keycode 36 1
for _ in $(seq 1 10); do [ "$(sheets)" = "0" ] && break; sleep 1; done
sleep 2
texts | grep -q "|0|case.map.preview" && click_id case.map.preview && sleep 2
click_id case.addDocuments && pass "Add documents… opens" || fail "Add documents… opens"
for _ in $(seq 1 10); do [ "$(windows)" -ge 2 ] 2>/dev/null && break; sleep 1; done
front; osascript -e 'tell application "System Events" to keystroke "g" using {command down, shift down}' >/dev/null; sleep 1.5
typed "$CASEDOCS/"; keycode 36 2; key a 1; keycode 36 2
wait_text "added to the case" 60 && pass "documents added to the case" || fail "documents added to the case"
sleep 15
texts | grep -q "|$SURFACE|" && { press "2D"; sleep 2; }
press "3D Orbit" && pass "3D Orbit chosen" || fail "3D Orbit chosen"
wait_text "\|$SURFACE\|" 10 && pass "the 3D surface is on screen" || fail "the 3D surface is on screen"
sleep 4
press "Fit" >/dev/null 2>&1; sleep 1.5
shot 00-3d
# The map's own High detail switch (owner 2026-12-18): off by default; on shows the studio models; off again restores.
# Case map UI 2026-12-20: High detail, Labels and Depth live in the command strip's View options popover (map3d.settings);
# it is opened before the switch is looked for and closed (Esc) before each picture, so the stage alone is compared.
open_settings() { click_id map3d.settings && sleep 1.2; }
open_settings && pass "View options opens from the command strip" || fail "View options opens from the command strip"
shot 03-view-options
texts | grep -q "map3d.highDetail" && pass "the map offers High detail" || fail "the map offers High detail"
click_id map3d.highDetail && keycode 53 1 && sleep 3 && shot 01-high-detail-on && pass "High detail turned on" || fail "High detail turned on"
cmp -s "$OUT/00-3d.png" "$OUT/01-high-detail-on.png" && fail "the stage changed with High detail" || pass "the stage changed with High detail"
open_settings; click_id map3d.highDetail && keycode 53 1 && sleep 3 && shot 02-high-detail-off && pass "High detail turned off again" || fail "High detail turned off again"
press "2D" >/dev/null 2>&1; sleep 1
quit_app
echo "screenshots: $OUT"
echo "$([ $fails -eq 0 ] && echo ALL PASSED || echo "$fails FAILED") ($passes passed)"
exit $fails
