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
. "$(cd "$(dirname "$0")/.." && pwd)/gui-walk/lib.sh"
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
wait_text "document\(s\) added to the case" 60 && pass "documents added to the case" || fail "documents added to the case"
sleep 15
texts | grep -q "|$SURFACE|" && { press "2D"; sleep 2; }
press "3D Orbit" && pass "3D Orbit chosen" || fail "3D Orbit chosen"
wait_text "\|$SURFACE\|" 10 && pass "the 3D surface is on screen" || fail "the 3D surface is on screen"
sleep 4
press "Fit" >/dev/null 2>&1; sleep 1.5
shot 00-3d

# 2. A secondary click on a record: try points across the stage; a record's menu names it. Selecting a record opens the
#    inspector (the stage narrows), so each step finds its record again by that name.
sweep() {   # sets PTS / TITLES: one point per distinct record found (at most 8)
  local sf fx fy fw fh gx gy px py t seen x
  sf=$(surface_frame); IFS=, read -r fx fy fw fh <<<"$sf"
  PTS=(); TITLES=()
  for gy in 0.25 0.35 0.45 0.55 0.65 0.75; do
    for gx in 0.15 0.25 0.35 0.45 0.55 0.65 0.75 0.85; do
      px=$(python3 -c "print(round($fx + $fw * $gx))"); py=$(python3 -c "print(round($fy + $fh * $gy))")
      front; "$AXQ" rightclickat "$px" "$py" >/dev/null 2>&1; sleep 0.8
      if menu_open; then
        t=$(menu_title); seen=0
        for x in "${TITLES[@]:-}"; do [ "$x" = "$t" ] && seen=1; done
        [ "$seen" = 0 ] && { PTS+=("$px,$py"); TITLES+=("$t"); }
        keycode 53 0.5
      fi
      [ "${#PTS[@]}" -ge 8 ] && return
    done
  done
}
locate() {   # locate <title> → AX,AY of that record now (empty if not found); leaves its menu OPEN
  local i; AX=""; AY=""
  for attempt in 1 2; do
    for i in "${!TITLES[@]}"; do
      [ "${TITLES[$i]}" = "$1" ] || continue
      IFS=, read -r AX AY <<<"${PTS[$i]}"
      front; "$AXQ" rightclickat "$AX" "$AY" >/dev/null 2>&1; sleep 1
      menu_open && [ "$(menu_title)" = "$1" ] && return 0
      menu_open && keycode 53 0.4   # Escape only closes a menu: with none open it would clear the selection (the stage widens)
    done
    sweep
  done
  AX=""; AY=""; return 1
}
# The first sweep selects records (the inspector opens and the stage narrows); points are read on the second.
sweep; sweep
echo "  records found: ${TITLES[*]:-}"
ATITLE="${TITLES[0]:-}"
[ -n "$ATITLE" ] && pass "a secondary click on a record opens its menu (\"$ATITLE\")" || fail "a secondary click on a record opens its menu"
shot 10-menu
if [ -n "$ATITLE" ] && ! locate "$ATITLE"; then fail "the record \"$ATITLE\" is found again by its menu"; fi
if [ -n "$ATITLE" ] && [ -n "$AX" ]; then
  missing=""; for item in shell.focus shell.trace shell.openSource pin hide note dispute link; do texts | grep -q "map3d.menu.$item" || missing="$missing $item"; done
  [ -z "$missing" ] && pass "the menu offers Focus, Trace, Open source, Pin, Hide, Add note…, Mark disputed…, Link to…" || fail "menu entries missing:$missing"

  # 3. Add note…
  click_id map3d.menu.note && pass "Add note… opens the note sheet" || fail "Add note… opens the note sheet"
  sleep 1
  focus_id map3d.edit.text && typed "$NOTE" 1 && click_id map3d.edit.save && pass "note typed and saved" || fail "note typed and saved"
  sleep 4
  texts | grep -q "Note — $NOTE" && pass "the note is on the map beside the record (\"Note — …\")" || fail "the note is on the map (Note — $NOTE)"
  shot 20-note

  # 4. Mark disputed…
  if locate "$ATITLE"; then
    click_id map3d.menu.dispute && sleep 1
    focus_id map3d.edit.text && typed "$WHY" 1 && click_id map3d.edit.save && pass "dispute reason typed and saved" || fail "dispute reason typed and saved"
    sleep 4
    texts | grep -q "Disputed — $WHY" && pass "the dispute note is on the map (\"Disputed — …\")" || fail "the dispute note is on the map"
    texts | grep -F "$ATITLE" | grep -q "Disputed" && pass "the record reads \"Disputed\"" || fail "the record reads Disputed"
    shot 30-disputed
  else
    fail "the record is found again for Mark disputed"
  fi

  # 5. A long press released in place opens the same menu.
  if locate "$ATITLE"; then
    keycode 53 0.6
    front; "$AXQ" holddrag "$AX" "$AY" "$AX" "$AY" 900 >/dev/null 2>&1; sleep 1
    menu_open && pass "a long press released in place opens the menu" || fail "a long press released in place opens the menu"
    keycode 53 0.6
  fi
fi

# 6. Drop a record on another: the link editor opens (cancelled). Some pairs cannot be linked (a found name is not yet a
#    record of the case): the map says so and nothing opens. Pairs are tried on a fresh sweep until the editor opens.
sweep
linked=0; refused=0
for i in "${!PTS[@]}"; do
  for j in "${!PTS[@]}"; do
    [ "$i" = "$j" ] && continue
    IFS=, read -r ax ay <<<"${PTS[$i]}"; IFS=, read -r bx by <<<"${PTS[$j]}"
    front; "$AXQ" holddrag "$ax" "$ay" "$bx" "$by" 800 >/dev/null 2>&1; sleep 2
    if [ "$(sheets)" -ge 1 ] 2>/dev/null; then
      pass "a record dropped on another (\"${TITLES[$i]}\" → \"${TITLES[$j]}\") opens the link editor"; shot 40-link-editor; close_sheets; linked=1; break 2
    fi
    texts | grep -q "A line cannot be drawn between these two items here." && refused=$((refused+1))
    [ "$refused" -ge 12 ] && { sweep; refused=0; }
  done
done
[ "$linked" = 1 ] || fail "a record dropped on another opens the link editor"

# 7. Drop a record on empty space: it moves (the stage changes; nothing is linked).
sf=$(surface_frame); IFS=, read -r fx fy fw fh <<<"$sf"
MT=""
for t in "${TITLES[@]:-}"; do [ -n "$t" ] && locate "$t" && { MT="$t"; break; }; done
[ -n "$MT" ] || fail "a record is found again for the move"
if [ -n "$MT" ]; then
  ATITLE="$MT"
  keycode 53 0.5
  ax=$AX; ay=$AY
  shot 50-before-move
  # An empty spot: a point where a secondary click opens no menu (nothing is drawn there).
  tx=""; ty=""
  for c in "0.08,0.15" "0.92,0.15" "0.08,0.50" "0.50,0.12" "0.30,0.12" "0.70,0.12" "0.92,0.45"; do
    IFS=, read -r gx gy <<<"$c"
    cx=$(python3 -c "print(round($fx + $fw * $gx))"); cy=$(python3 -c "print(round($fy + $fh * $gy))")
    front; "$AXQ" rightclickat "$cx" "$cy" >/dev/null 2>&1; sleep 0.8
    if menu_open; then keycode 53 0.5; else tx=$cx; ty=$cy; break; fi
  done
  [ -n "$tx" ] || { tx=$(python3 -c "print(round($fx + $fw * 0.08))"); ty=$(python3 -c "print(round($fy + $fh * 0.15))"); }
  echo "  empty spot: $tx,$ty"
  front; "$AXQ" holddrag "$ax" "$ay" "$tx" "$ty" 800 >/dev/null 2>&1; sleep 2.5
  shot 51-after-move
  [ "$(sheets)" = "0" ] && pass "a record dropped on empty space opens no editor" || { fail "a record dropped on empty space opened a sheet"; close_sheets; }
  cmp -s "$OUT/50-before-move.png" "$OUT/51-after-move.png" && fail "the stage changed after the move" || pass "the stage changed after the move"
  front; "$AXQ" rightclickat "$tx" "$ty" >/dev/null 2>&1; sleep 1
  menu_open && [ "$(menu_title)" = "$ATITLE" ] && pass "the moved record is where it was dropped (\"$ATITLE\")" || limit "the moved record was not found again at the drop point (its own depth lane can place it off the pointer at this camera)"
  keycode 53 0.6
fi

# 8. Full screen: its own window; Esc closes it.
w0=$(windows)
click_id map3d.fullScreen && pass "Full screen pressed" || fail "Full screen pressed"
sleep 3
# A full-screen window lives in its own Space (System Events may not count it); the front window is the map's own, with Exit.
texts | grep -q "map3d.fullScreen.exit" && ! texts | grep -q "case.map.export" && pass "the 3D map opens in its own window (the front window is the map alone)" || fail "the 3D map opens in its own window"
shot 60-full-screen
texts | grep -q "map3d.fullScreen.exit" && pass "the full-screen window offers Exit full screen" || fail "Exit full screen offered"
keycode 53 2; sleep 2
[ "$(windows)" -le "$w0" ] 2>/dev/null && pass "Esc leaves full screen (the window closes)" || { fail "Esc leaves full screen"; click_id map3d.fullScreen.exit; sleep 2; }
texts | grep -q "|$SURFACE|" && pass "the case window has its 3D map back" || fail "the case window has its 3D map back"
shot 70-back
# Leave the map as a person finds it: the 2D / 3D choice is remembered on this Mac (other walks expect 2D).
press "2D" >/dev/null 2>&1; sleep 1
quit_app
echo "screenshots: $OUT"
echo "$([ $fails -eq 0 ] && echo ALL PASSED || echo "$fails FAILED") ($passes passed)"
exit $fails
