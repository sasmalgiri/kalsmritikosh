#!/bin/bash
# Shared helpers of the automatic GUI walks (scripts/gui-walk-l1.sh). Source it; it defines BID, OUT, APP and the
# functions below. Everything goes through System Events (no XCTest Automation Mode) and screencapture.
BID="ecosanskritiinnovation.Kalsmritikosh"
OUT="${OUT:-/tmp/gui-walk-$(date +%Y%m%d-%H%M%S)}"
mkdir -p "$OUT"
# APP=/path/to/Kalsmritikosh.app picks the build (default: the Debug app Xcode last made in DerivedData).
APP="${APP:-$(ls -d ~/Library/Developer/Xcode/DerivedData/Kalsmritikosh-*/Build/Products/Debug/Kalsmritikosh.app 2>/dev/null | head -1)}"
[ -n "$APP" ] && [ -d "$APP" ] && APP="$(cd -P "$APP" && pwd -P)"   # /tmp → /private/tmp, as System Events reports it
GW_HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROC="tell application \"System Events\" to tell (first process whose bundle identifier is \"$BID\")"
fails=0; passes=0
pass() { echo "PASS $1"; passes=$((passes+1)); }
fail() { echo "FAIL $1"; fails=$((fails+1)); }
check() { if [ "$1" = 0 ]; then pass "$2"; else fail "$2"; fi; }   # check <status> <label>
front() { osascript -e "tell application \"System Events\" to set frontmost of (first process whose bundle identifier is \"$BID\") to true" >/dev/null 2>&1; sleep 0.5; }
ax() { osascript -e "$PROC to $1" 2>/dev/null; }
key() { front; osascript -e "tell application \"System Events\" to keystroke \"$1\" using command down" >/dev/null 2>&1; sleep "${2:-2}"; }
keycode() { front; osascript -e "tell application \"System Events\" to key code $1" >/dev/null 2>&1; sleep "${2:-1}"; }
typed() { front; osascript -e "tell application \"System Events\" to keystroke \"$1\"" >/dev/null 2>&1; sleep "${2:-1}"; }
title() { ax "get name of window 1"; }
sheets() { ax "count sheets of window 1"; }
windows() { ax "count windows"; }
shot() {   # the app's front window only
  front
  local b; b=$(ax "get {position, size} of window 1" | tr -d ' ')
  local x y w h; IFS=, read -r x y w h <<<"$b"
  screencapture -x -R"$x,$y,$w,$h" "$OUT/$1.png" 2>/dev/null
}
# axq (gui-walk/axq.swift) reads the AX tree in about a second; AppleScript's `entire contents` takes minutes on a full
# case screen. Built once into $OUT with Xcode's compiler; without it the AppleScript helpers are used.
AXQ="$OUT/.axq"
if [ ! -x "$AXQ" ]; then
  mkdir -p "$OUT/.mc"
  DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer} xcrun swiftc -O -module-cache-path "$OUT/.mc" \
    -o "$AXQ" "$GW_HERE/axq.swift" >/dev/null 2>&1 || AXQ=""
fi
# Every text of every app window and its sheets, one element per line: role|title|description|value|identifier.
texts() {
  if [ -n "$AXQ" ]; then "$AXQ" dump 2>/dev/null; return; fi
  {
    osascript "$GW_HERE/axdump.applescript" window
    if [ "$(sheets)" -ge 1 ] 2>/dev/null; then
      osascript "$GW_HERE/axdump.applescript" sheet
      [ "$(ax 'count sheets of sheet 1 of window 1')" -ge 1 ] 2>/dev/null && osascript "$GW_HERE/axdump.applescript" sheet2
    fi
  } 2>/dev/null
}
sheet_texts() { if [ -n "$AXQ" ]; then "$AXQ" dump sheet 2>/dev/null; else osascript "$GW_HERE/axdump.applescript" sheet 2>/dev/null; fi; }
limits=0
limit() { echo "LIMIT $1"; limits=$((limits+1)); }   # a stated limit of the product (e.g. without AI), not a walk failure
click_id() { front; [ -n "$AXQ" ] && [ "$("$AXQ" click "$1" 2>/dev/null)" = "clicked" ] && return 0; [ "$(osascript "$GW_HERE/axclick.applescript" "$1" 2>/dev/null)" = "clicked" ]; }
focus_id() { front; [ -n "$AXQ" ] && [ "$("$AXQ" focus "$1" 2>/dev/null)" = "focused" ] && return 0; [ "$(osascript "$GW_HERE/axclick.applescript" "$1" focus 2>/dev/null)" = "focused" ]; }
segment_id() { front; [ -n "$AXQ" ] && [ "$("$AXQ" segment "$1" "$2" 2>/dev/null)" = "clicked" ] && return 0; [ "$(osascript "$GW_HERE/axclick.applescript" "$1" "radio:$2" 2>/dev/null)" = "clicked" ]; }
menu_id() {   # menu_id <identifier> <item title>
  front; local r
  if [ -n "$AXQ" ]; then r=$("$AXQ" menu "$1" "$2" 2>/dev/null); else r=$(osascript "$GW_HERE/axmenu.applescript" "$@" 2>/dev/null); fi
  [ "$r" = "chosen" ] || { echo "  (menu $1: $r)"; return 1; }
}
# Case toolbar 2026-12-20 — the case window: "Case map | Case sections" is a segmented control in the window toolbar
# (case.map.switch, shown while Case maps is on); the Case maps switch itself is an item of the header's Case menu
# (case.menu.case). case_view <"Case map"|"Case sections">; case_maps_on turns Case maps on when it is off.
# The toolbar drops the switch in a window narrower than ~1,400 pt; the Case menu holds the same choice (2026-12-22).
case_view() {
  segment_id case.map.switch "$1" && return 0
  if [ "$1" = "Case map" ]; then menu_id case.menu.case "Show the case map"; else menu_id case.menu.case "Show the case sections"; fi
}
# Case maps must be on for the map steps. A UI-test launch clears the preferences (on by default), but the system Open
# panel of a sandboxed app brings the person's saved preferences back into the run (2026-12-22, logged: unset before the
# panel, false after it) — so the switch is read, never toggled blindly: "Show the case map" is in the Case menu only
# while Case maps is on.
case_maps_on() {
  for _ in $(seq 1 10); do texts | grep -qE "\|case.map.switch$|case.map.export" && return 0; sleep 1; done
  local items; items=$("$AXQ" menu case.menu.case "__list__" 2>/dev/null)
  echo "$items" | grep -q "Show the case map" && return 0
  echo "  (case maps: off — turning it on)"; menu_id case.menu.case "Case maps" && sleep 2
}
# Controls without an identifier (axq only): by exact title / description; the n-th when several share it.
press() { front; [ "$("$AXQ" press "$@" 2>/dev/null)" = "clicked" ]; }                 # press <id|label> [n]
ctx() { front; local r; r=$("$AXQ" ctx "$1" "$2" 2>/dev/null); [ "$r" = chosen ] || { echo "  (ctx $1: $r)"; keycode 53 0.5; return 1; }; }
menut() { front; local r; r=$("$AXQ" menut "$1" "$2" 2>/dev/null); [ "$r" = chosen ] || { echo "  (menu $1: $r)"; return 1; }; }
field() { front; [ "$("$AXQ" field "$@" 2>/dev/null)" = "focused" ]; }                 # field <id|placeholder> [n]
fill() { field "$1" ${3:-} && { typed "$2"; return 0; }; echo "  (no field $1)"; return 1; }   # fill <field> <text> [n]
mouse() { front; [ "$("$AXQ" mouse "$@" 2>/dev/null)" = "clicked" ]; }                 # mouse <id|label> [right]
wait_text() {   # wait_text <regex> <seconds>
  local i; for i in $(seq 1 "$2"); do texts | grep -Eq "$1" && return 0; sleep 1; done; return 1
}
# The walked copy only (another agent's test host has the same bundle identifier but another path).
app_pids() {
  osascript -e "tell application \"System Events\"
    set out to {}
    repeat with p in (every process whose bundle identifier is \"$BID\")
      try
        if POSIX path of (application file of p) starts with \"${APP%/}\" then set end of out to unix id of p
      end try
    end repeat
    set AppleScript's text item delimiters to \" \"
    return out as text
  end tell" 2>/dev/null
}
app_pid() { app_pids | awk '{print $1}'; }
quit_app() {   # SIGTERM, then SIGKILL (a modal save panel can hold the app)
  local pids; pids=$(app_pids); [ -n "$pids" ] || return 0
  kill $pids 2>/dev/null; sleep 3
  pids=$(app_pids); [ -n "$pids" ] && { kill -9 $pids 2>/dev/null; sleep 2; }
  return 0
}
launch_app() {   # always the throwaway ledger: never launch without --ui-test --acceptance-case
  quit_app
  # One copy at a time: another copy (a test host, another walk) would take the clicks and keystrokes.
  local n; for n in $(seq 1 60); do
    [ -z "$(osascript -e "tell application \"System Events\" to get unix id of every process whose bundle identifier is \"$BID\"" 2>/dev/null)" ] && break
    sleep 2
  done
  [ -n "$(osascript -e "tell application \"System Events\" to get unix id of every process whose bundle identifier is \"$BID\"" 2>/dev/null)" ] && { echo "FAIL another copy of the app is running — not launching"; exit 3; }
  # LAUNCH_EXTRA: more arguments, e.g. preference overrides for one run (`-kalsmritikosh.product.studioOutputs YES`)
  # WALK_PLAN: the simulated plan (default aiIncluded; WALK_PLAN= launches with no plan, as a new person).
  # WALK_LANG: the interface language for this run only (e.g. de, hi, zh-Hans), given as `-AppleLanguages (xx)` in the
  # launch's argument domain — volatile, never written to any preference file.
  local plan="${WALK_PLAN-aiIncluded}" lang=()
  [ -n "${WALK_LANG:-}" ] && lang=(-AppleLanguages "($WALK_LANG)")
  open -n "$APP" --args --ui-test --acceptance-case ${plan:+--ui-walk-simulated-plan=$plan} ${lang[@]+"${lang[@]}"} ${LAUNCH_EXTRA:-}
  local i; for i in $(seq 1 30); do [ "$(windows)" -ge 1 ] 2>/dev/null && break; sleep 1; done
  sleep 6
}
# The save panel (NSSavePanel.runModal, a window of its own): go to the folder, keep the suggested name, Save.
# save_into <folder> → 0 when a panel was there and closed.
# (a SwiftUI .fileExporter's panel is a sheet of the window: its identifier is "save-panel")
save_panel_open() { ax "get name of every window" | grep -q "Save\|Export\|Untitled" || [ "$(ax 'count (windows whose subrole is "AXDialog")')" -ge 1 ] 2>/dev/null \
  || { [ -n "$AXQ" ] && "$AXQ" dump sheet 2>/dev/null | grep -q "|save-panel$"; }; }
save_into() {
  local dir="$1" i
  for i in $(seq 1 15); do save_panel_open && break; sleep 1; done
  save_panel_open || return 1
  front
  osascript -e 'tell application "System Events" to keystroke "g" using {command down, shift down}' >/dev/null; sleep 1.5
  osascript -e "tell application \"System Events\" to keystroke \"$dir\"" >/dev/null; sleep 1
  osascript -e 'tell application "System Events" to key code 36' >/dev/null; sleep 1.5
  osascript -e 'tell application "System Events" to key code 36' >/dev/null; sleep 2
  # "Replace?" — a same-named file from an earlier route: replace it.
  ax "get name of every button of sheet 1 of window 1" 2>/dev/null | grep -q "Replace" && ax 'click button "Replace" of sheet 1 of window 1' >/dev/null
  # "then" — another panel follows at once (the PNG's table): do not wait for this one to be gone
  [ "${2:-}" = then ] && { sleep 2; return 0; }
  for i in $(seq 1 10); do save_panel_open || return 0; sleep 1; done
  return 1
}
# newest_file <folder> <glob> → the newest matching file, if any, non-empty
newest_file() { ls -t "$1"/$2 2>/dev/null | head -1; }
nonempty() { [ -n "$1" ] && [ -s "$1" ]; }
# The app's window at the screen's usable size (1440 × 900 at most), top-left under the menu bar. Since CS6/E05 the case
# screen keeps the map in its lower part, and at the app's own default (556 pt tall in the 2026-12-15 walk) cards, job rows
# and menus sat below the fold, outside the AX tree. size_window [w h] → prints the size it got.
screen_usable() {   # → x,top,w,h of the main screen's visible frame (top measured from the screen's top edge)
  osascript -l JavaScript -e 'ObjC.import("AppKit"); var s=$.NSScreen.mainScreen, f=s.frame, v=s.visibleFrame;
    [v.origin.x, f.size.height - v.origin.y - v.size.height, v.size.width, v.size.height].map(Math.round).join(",")' 2>/dev/null
}
size_window() {
  local u x top w h tw="${1:-1440}" th="${2:-900}"
  u=$(screen_usable); IFS=, read -r x top w h <<<"$u"
  [ -n "${w:-}" ] || { echo "  (size_window: no screen size)"; return 1; }
  [ "$tw" -gt "$w" ] && tw=$w; [ "$th" -gt "$h" ] && th=$h
  front
  ax "set position of window 1 to {$x, $top}" >/dev/null
  ax "set size of window 1 to {$tw, $th}" >/dev/null; sleep 1.5
  ax "get size of window 1" | tr -d ' '
}
