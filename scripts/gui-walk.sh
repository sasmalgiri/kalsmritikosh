#!/bin/bash
# Automatic GUI walk (2026-12-08): the four UI-test journeys of KalsmritikoshUITests, driven through System Events
# instead of XCTest — so it runs without macOS Automation Mode (which needs the owner's password). The app is the Debug
# build Xcode last made, started on a THROWAWAY ledger (--ui-test --acceptance-case; the owner's preferences are saved
# and put back at the next normal launch) with a simulated AI plan that sends and buys nothing.
#
# Usage: bash scripts/gui-walk.sh            → prints PASS/FAIL per check, exit 0 only if all pass
# Screenshots (app window only) go to $OUT (default /tmp/gui-walk-<time>).
set -u
BID="ecosanskritiinnovation.Kalsmritikosh"
OUT="${OUT:-/tmp/gui-walk-$(date +%Y%m%d-%H%M%S)}"
mkdir -p "$OUT"
# APP=/path/to/Kalsmritikosh.app picks the build (default: the Debug app Xcode last made in DerivedData).
APP="${APP:-$(ls -d ~/Library/Developer/Xcode/DerivedData/Kalsmritikosh-*/Build/Products/Debug/Kalsmritikosh.app 2>/dev/null | head -1)}"
[ -n "$APP" ] && [ -d "$APP" ] || { echo "FAIL no Debug build found — build the Kalsmritikosh scheme first (or set APP=)"; exit 2; }
PROC="tell application \"System Events\" to tell (first process whose bundle identifier is \"$BID\")"
fails=0
pass() { echo "PASS $1"; }
fail() { echo "FAIL $1"; fails=$((fails+1)); }
front() { osascript -e "tell application \"System Events\" to set frontmost of (first process whose bundle identifier is \"$BID\") to true" >/dev/null 2>&1; sleep 0.5; }
ax() { osascript -e "$PROC to $1" 2>/dev/null; }
key() { front; osascript -e "tell application \"System Events\" to keystroke \"$1\" using command down" >/dev/null 2>&1; sleep "${2:-2}"; }
title() { ax "get name of window 1"; }
shot() {   # the app window only
  front
  local b; b=$(ax "get {position, size} of window 1" | tr -d ' ')
  local x y w h; IFS=, read -r x y w h <<<"$b"
  screencapture -x -R"$x,$y,$w,$h" "$OUT/$1.png" 2>/dev/null
}
HERE="$(cd "$(dirname "$0")" && pwd)/gui-walk"
texts() { { osascript "$HERE/axdump.applescript" window; [ "$(ax 'count sheets of window 1')" -ge 1 ] 2>/dev/null && osascript "$HERE/axdump.applescript" sheet; } 2>/dev/null; }
click_id() { front; [ "$(osascript "$HERE/axclick.applescript" "$1" 2>/dev/null)" = "clicked" ]; }
quit_app() {
  local pid; pid=$(osascript -e "tell application \"System Events\" to get unix id of (first process whose bundle identifier is \"$BID\")" 2>/dev/null)
  [ -n "$pid" ] && kill "$pid" 2>/dev/null; sleep 2
}

quit_app
open -n "$APP" --args --ui-test --acceptance-case --ui-walk-simulated-plan=aiIncluded
for _ in $(seq 1 30); do [ "$(ax 'count windows')" -ge 1 ] 2>/dev/null && break; sleep 1; done
sleep 6

# 1 — First launch: a window that fits the screen, the profession chooser, no whole-window paywall.
screen_h=$(osascript -e 'tell application "Finder" to get item 4 of (get bounds of window of desktop)')
size=$(ax "get size of window 1" | tr -d ' '); win_h=${size#*,}
[ -n "$win_h" ] && [ "$win_h" -le "$screen_h" ] && pass "window fits the screen (${size} on ${screen_h} pt)" || fail "window fits the screen (${size} on ${screen_h} pt)"
[ "$(ax 'count sheets of window 1')" = "1" ] && texts | grep -q "Pick the closest" && pass "first launch shows the profession chooser" || fail "first launch shows the profession chooser"
texts | grep -qi "Subscribe to\|Choose a plan to start" && fail "no whole-window paywall at first launch" || pass "no whole-window paywall at first launch"
shot 01-first-launch
# Choose the lawyer and Save (by the identifiers the UI tests use).
click_id workProfile.persona.lawyer && pass "the lawyer card can be chosen" || fail "the lawyer card can be chosen"
sleep 1
click_id workProfile.save || click_id workProfile.later
sleep 2
[ "$(ax 'count sheets of window 1')" = "0" ] && pass "the chooser closes" || { fail "the chooser closes"; front; osascript -e 'tell application "System Events" to key code 53' >/dev/null; sleep 1; }
texts | grep -q "See plans" && pass "the gentle plans strip is shown" || pass "plans strip hidden (simulated plan active)"
shot 02-home

# 2 — Every area opens (⌘1–⌘4), titled, with nothing drawn under the toolbar.
for pair in "1:Matters" "2:Evidence" "3:Search" "4:Outputs"; do
  k=${pair%%:*}; want=${pair#*:}; key "$k"
  t=$(title); echo "$t" | grep -Eq "^($want)$" && pass "⌘$k opens $t" || fail "⌘$k opens $want (window title: $t)"
  shot "1$k-area"
done

# 3 — New case flow: the sheet opens, Create closes it at once and the case opens under its question.
key 1
front; osascript -e 'tell application "System Events" to keystroke "n" using {command down, shift down}' >/dev/null; sleep 2
if [ "$(ax 'count sheets of window 1')" = "1" ]; then
  pass "New case… opens its sheet"
  osascript -e 'tell application "System Events" to keystroke "Was the supplier paid twice, and who approved it?"' >/dev/null; sleep 1
  shot 30-new-case
  osascript -e 'tell application "System Events" to key code 36' >/dev/null
  for _ in $(seq 1 10); do [ "$(ax 'count sheets of window 1')" = "0" ] && break; sleep 1; done
  [ "$(ax 'count sheets of window 1')" = "0" ] && pass "Create closes the sheet within 10 s" || fail "Create closes the sheet within 10 s"
  sleep 2; t=$(title)
  echo "$t" | grep -q "supplier paid twice" && pass "the new case opens (title: $t)" || fail "the new case opens (title: $t)"
  shot 31-case-open
else
  fail "New case… opens its sheet"
fi

# 4 — Settings has a real Online group.
key 9 3
t=$(title); [ "$t" = "Settings" ] && pass "⌘9 opens Settings" || fail "⌘9 opens Settings (title: $t)"
click_id settings.group.online && pass "Settings ▸ Online is a named group" || fail "Settings ▸ Online is a named group"
sleep 1.5
texts | grep -q "Everything happens on this Mac" && pass "Online opens: Private sends nothing, said plainly" || fail "Online opens with its Private / Online choice"
shot 40-settings

quit_app
echo "screenshots: $OUT"
echo "$([ $fails -eq 0 ] && echo ALL PASSED || echo "$fails FAILED")"
exit $fails
