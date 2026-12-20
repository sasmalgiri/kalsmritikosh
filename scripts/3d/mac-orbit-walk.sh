#!/bin/bash
# 3D kit §7 stage 7, item (e) — the on-screen Mac frame sequence of the live 3D map, driven through System Events like
# scripts/gui-walk-l1.sh (no XCTest Automation Mode). The app is the Debug build Xcode last made, on the THROWAWAY ledger
# of the supplier-payment acceptance case (--ui-test --acceptance-case) with the simulated AI plan that sends nothing.
#
#   1. choose the investigator → Evidence ▸ Read all folders until "Ready" → New case from the question (the same first
#      steps as the L1 walk);
#   2. the map's 2D / 3D switch is there (the release default: the flag on) and the map is 2D until 3D Orbit is chosen
#      (a 3D mode remembered from an earlier run on this Mac is put back to 2D first and said);
#   3. 3D Orbit, then Add documents (the acceptance folder) WHILE the 3D stage is open: the stage must redraw with the
#      new records on its own (found 2026-12-16: it stayed empty; fixed the same day) — judged by the stage region of the
#      screenshot: an empty stage compresses to ~260 KB, drawn records to ~400 KB;
#   4. frames at 0°, 90°, 180°, 270° and 360° of yaw (a real pointer drag of 224.4 pt each: yaw = −0.007 rad per point,
#      so 224.4 pt = π/2), at the normal depth (100 %) and at the maximum depth (165 %), one at 0 % (flat), and one from
#      behind and below (180°, three down-arrow steps of tilt);
#   5. the disabled path on the SAME build: a second launch with `-spatialMapEnabled NO` — no 2D / 3D switch, the 2D map
#      exactly as before.
#
# Usage: APP=/path/to/Kalsmritikosh.app bash scripts/3d/mac-orbit-walk.sh
#   OUT=<dir> screenshots (default /tmp/orbit-walk-<time>). Prints PASS/FAIL per check; exit 0 only if every check passes.
set -u
OUT="${OUT:-/tmp/orbit-walk-$(date +%Y%m%d-%H%M%S)}"
. "$(cd "$(dirname "$0")/.." && pwd)/gui-walk/lib.sh"
[ -n "$APP" ] && [ -d "$APP" ] || { echo "FAIL no Debug build found — build the Kalsmritikosh scheme first (or set APP=)"; exit 2; }
[ -n "$AXQ" ] || { echo "FAIL the accessibility helper (gui-walk/axq.swift) did not build"; exit 2; }
CASEDOCS="$HOME/Library/Containers/$BID/Data/tmp/acceptance-case-documents"
QUESTION="Was the supplier paid twice, and who approved it?"
SURFACE="3D map of the case"      # the 3D drawing's accessibility label (MacSpatialText.strings.surfaceLabel)
STEP=224.4                        # points of drag for 90° of yaw (OrbitCamera.orbit: yaw −= 0.007·Δx)
EMPTY_STAGE_MAX=320000            # bytes of the stage crop (1600 × 600 px at 2×) below which nothing is drawn

close_sheets() { local i; for i in 1 2 3; do [ "$(sheets)" = "0" ] && return; keycode 53 1; done; }
surface_up() { texts | grep -q "|$SURFACE|"; }
switch_present() { texts | grep -q "^AXRadioButton||3D Orbit"; }

# ---------- the case (as the L1 walk) ----------
open_case() {   # open_case <read the folders first: yes|no>
  [ "$(sheets)" = "1" ] && texts | grep -q "Pick the closest" && pass "first launch: the profession chooser" || fail "first launch: the profession chooser"
  click_id workProfile.persona.investigator || true
  sleep 1; click_id workProfile.save || click_id workProfile.later; sleep 2
  close_sheets
  size_window 1440 900 >/dev/null 2>&1 || true
  if [ "$1" = yes ]; then
    key 2 3
    click_id sources.readAll && pass "Evidence ▸ Read all folders pressed" || fail "Evidence ▸ Read all folders pressed"
    sleep 3
    wait_text "\|Ready\|" 180 && pass "documents read: \"Ready\" shown" || fail "documents read: \"Ready\" within 3 min"
  fi
  key 1 2
  front; osascript -e 'tell application "System Events" to keystroke "n" using {command down, shift down}' >/dev/null; sleep 2
  typed "$QUESTION"; keycode 36 1
  for _ in $(seq 1 10); do [ "$(sheets)" = "0" ] && break; sleep 1; done
  sleep 2; t=$(title)
  echo "$t" | grep -q "supplier paid twice" && pass "case created from the question (title: $t)" || fail "case created from the question (title: $t)"
  texts | grep -q "|0|case.map.preview" && click_id case.map.preview && sleep 2
  texts | grep -q "case.map.export" && pass "the case opens on its map" || fail "the case opens on its map"
}
add_documents() {
  click_id case.addDocuments && pass "Add documents… opens" || fail "Add documents… opens"
  for _ in $(seq 1 10); do [ "$(windows)" -ge 2 ] 2>/dev/null && break; sleep 1; done
  front; osascript -e 'tell application "System Events" to keystroke "g" using {command down, shift down}' >/dev/null; sleep 1.5
  typed "$CASEDOCS/"; keycode 36 2; key a 1; keycode 36 2
  wait_text "added to the case" 60 && pass "documents added to the case" || fail "documents added to the case"
  wait_text "Read: [1-9]|added to the case · [0-9]+ not read" 30 || true
}

# ---------- the 3D frames ----------
surface_frame() { "$AXQ" frame "$SURFACE" 2>/dev/null; }
orbit_90() {   # one 90° step of yaw: a leftward drag across the surface (yaw grows by π/2)
  local f x y w h; f=$(surface_frame); IFS=, read -r x y w h <<<"$f"
  [ -n "$w" ] || { echo "  (no surface frame)"; return 1; }
  local sx sy ex
  sx=$(python3 -c "print($x + $w * 0.62)"); sy=$(python3 -c "print($y + $h * 0.56)"); ex=$(python3 -c "print($sx - $STEP)")
  front; "$AXQ" drag "$sx" "$sy" "$ex" "$sy" >/dev/null 2>&1; sleep 1.2
}
frame_shot() {   # frame_shot <name> <what>: the window, after the scene has settled
  sleep 0.8; shot "$1"
  [ -s "$OUT/$1.png" ] && pass "frame $1 — $2" || fail "frame $1 — $2 (no screenshot)"
}
stage_bytes() {   # the stage region of a window screenshot (window 1440 × 846 pt at 2×), as compressed PNG bytes
  sips -s format png --cropOffset 960 500 --cropToHeightWidth 600 1600 "$OUT/$1.png" --out "$OUT/.crop-$1.png" >/dev/null 2>&1 \
    && stat -f %z "$OUT/.crop-$1.png"
}
stage_drawn() {   # stage_drawn <shot name> <what>
  local b; b=$(stage_bytes "$1")
  if [ -n "$b" ] && [ "$b" -gt "$EMPTY_STAGE_MAX" ]; then pass "$2 (stage crop $b bytes)"; else fail "$2 (stage crop ${b:-?} bytes — an empty stage is ~260,000)"; fi
}

launch_app
open_case yes
if switch_present; then pass "the 2D / 3D switch is in the map (flag on by default)"; else fail "the 2D / 3D switch is in the map (flag on by default)"; fi
if surface_up; then echo "  (3D Orbit was remembered from an earlier run on this Mac — putting the map back to 2D first)"; press "2D"; sleep 2; fi
surface_up && fail "the map is 2D until the person chooses 3D Orbit" || pass "the map is 2D until the person chooses 3D Orbit"
shot 00-2d-map
press "3D Orbit" && pass "3D Orbit chosen" || fail "3D Orbit chosen"
wait_text "\|$SURFACE\|" 10 && pass "the 3D surface is on screen" || fail "the 3D surface is on screen"
sleep 3   # the first-use sweep (1.7 s) and the labels
shot 05-3d-before-documents
stage_drawn 05-3d-before-documents "the question-only case is drawn in 3D"
add_documents
sleep 20
shot 06-3d-after-documents
stage_drawn 06-3d-after-documents "documents added while 3D Orbit is open: the stage redraws with the new records on its own"
surface_up && pass "still in 3D after the documents" || fail "still in 3D after the documents"
# Case map UI 2026-12-20: Depth is in the command strip's View options popover; open it to read or set the slider, close it
# (Esc) before each picture so only the stage is in it.
open_settings() { click_id map3d.settings && sleep 1.2; }
open_settings; front; "$AXQ" value "Depth" 2>/dev/null | grep -q "^1$" && pass "depth 100 % at the start" || fail "depth 100 % at the start (value: $("$AXQ" value Depth 2>/dev/null))"
keycode 53 1
press "Fit" >/dev/null 2>&1; sleep 1.5   # Home: yaw 0 (whole turns kept), home tilt and distance, 100 % depth
frame_shot 10-normal-000 "0°, normal depth"
orbit_90; frame_shot 11-normal-090 "90°, normal depth"
orbit_90; frame_shot 12-normal-180 "180° (from behind), normal depth"
# from behind and below: three down-arrow steps of tilt (0.36 − 3 × 0.24), then back up
sf=$(surface_frame); IFS=, read -r fx fy fw fh <<<"$sf"
cx=$(python3 -c "print($fx + $fw * 0.9)"); cy=$(python3 -c "print($fy + $fh * 0.2)")
front; "$AXQ" clickat "$cx" "$cy" >/dev/null 2>&1; sleep 0.8   # an empty corner of the surface: keyboard focus
keycode 125 0.9; keycode 125 0.9; keycode 125 1.2
frame_shot 13-normal-180-low "180°, from behind and below"
keycode 126 0.9; keycode 126 0.9; keycode 126 1.2
orbit_90; frame_shot 14-normal-270 "270°, normal depth"
orbit_90; frame_shot 15-normal-360 "360°, normal depth"
open_settings; front; r=$("$AXQ" setval "Depth" 1.65 2>/dev/null); [ "$r" = set ] && pass "Depth set to the maximum (165 %)" || fail "Depth set to the maximum ($r)"
keycode 53 1
sleep 1.5
frame_shot 20-max-000 "0° (one turn later), maximum depth"
orbit_90; frame_shot 21-max-090 "90°, maximum depth"
orbit_90; frame_shot 22-max-180 "180° (from behind), maximum depth"
orbit_90; frame_shot 23-max-270 "270°, maximum depth"
orbit_90; frame_shot 24-max-360 "360°, maximum depth"
open_settings; front; r=$("$AXQ" setval "Depth" 0 2>/dev/null); [ "$r" = set ] && pass "Depth set to 0 % (flat)" || fail "Depth set to 0 % ($r)"
keycode 53 1
sleep 1.5
frame_shot 30-flat-000 "0°, flat (0 %)"
open_settings; front; "$AXQ" setval "Depth" 1 >/dev/null 2>&1; keycode 53 1
# every orbit frame must differ from its neighbour (the drag turned the camera) and show drawn records
prev=""; for n in 10-normal-000 11-normal-090 12-normal-180 14-normal-270 15-normal-360 20-max-000 21-max-090 22-max-180 23-max-270 24-max-360; do
  stage_drawn "$n" "records drawn in frame $n"
  if [ -n "$prev" ]; then cmp -s "$OUT/$prev.png" "$OUT/$n.png" && fail "frame $n differs from $prev" || pass "frame $n differs from $prev"; fi
  prev=$n
done
press "2D" && pass "back to 2D" || fail "back to 2D"
sleep 1.5
surface_up && fail "2D again: the 3D surface is gone" || pass "2D again: the 3D surface is gone"
texts | grep -q "case.map.export" && pass "the 2D map is back with its toolbar" || fail "the 2D map is back with its toolbar"
shot 40-2d-again
quit_app

# ---------- the disabled path on the same build ----------
LAUNCH_EXTRA="-spatialMapEnabled NO" launch_app
open_case no
if switch_present; then fail "disabled (-spatialMapEnabled NO): no 2D / 3D switch"; else pass "disabled (-spatialMapEnabled NO): no 2D / 3D switch"; fi
surface_up && fail "disabled: no 3D surface" || pass "disabled: no 3D surface"
texts | grep -q "case.map.export" && pass "disabled: the 2D map with its toolbar" || fail "disabled: the 2D map with its toolbar"
shot 50-disabled-2d
quit_app

echo "screenshots: $OUT"
echo "$([ $fails -eq 0 ] && echo ALL PASSED || echo "$fails FAILED") ($passes passed)"
exit $fails
