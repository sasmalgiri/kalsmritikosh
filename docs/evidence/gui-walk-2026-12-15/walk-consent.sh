#!/bin/bash
# Ad-hoc agent walk 2026-12-15 for gate ui-consent-and-plans (throwaway ledger only, via lib.sh launch_app).
set -u
R="$(git rev-parse --show-toplevel)"   # run from inside the repository
. "$R/scripts/gui-walk/lib.sh"
CASEDOCS="$HOME/Library/Containers/$BID/Data/tmp/acceptance-case-documents"
QUESTION="Was the supplier paid twice, and who approved it?"
dump() { texts > "$OUT/$1.txt"; }
close_sheets() { local i; for i in 1 2 3; do [ "$(sheets)" = "0" ] && return; keycode 53 1; done; }

launch_app
click_id workProfile.persona.investigator; sleep 1; click_id workProfile.save || click_id workProfile.later; sleep 2; close_sheets
key 2 3; click_id sources.readAll; sleep 3
wait_text "\|Ready\|" 180 && pass "documents read" || fail "documents read"
key 1 2
front; osascript -e 'tell application "System Events" to keystroke "n" using {command down, shift down}' >/dev/null; sleep 2
typed "$QUESTION"; keycode 36 1; sleep 4
click_id case.addDocuments; for _ in $(seq 1 10); do [ "$(windows)" -ge 2 ] 2>/dev/null && break; sleep 1; done
front; osascript -e 'tell application "System Events" to keystroke "g" using {command down, shift down}' >/dev/null; sleep 1.5
typed "$CASEDOCS/"; keycode 36 2; key a 1; keycode 36 2
wait_text "document\(s\) added to the case" 60 && pass "case with documents" || fail "case with documents"
sleep 3; shot c00-case; dump c00-case

# A first question with Online off brings up the one-step "Turn on AI…" prompt.
click_id case.ask.open; sleep 2; focus_id ask.question || true
typed "Was invoice INV-2041 paid twice?"; keycode 36 2
wait_text "Confidence:|search results|Search results" 90; sleep 2; dump c00b-offline-answer; shot offline-results
click_id case.ask.done || keycode 53 1; sleep 2; close_sheets
wait_text "aiSetup.prompt.action" 20
# Turn on AI (one step)
if click_id aiSetup.prompt.action || press "Turn on AI…" || click_id online.turnOnAI; then
  sleep 3; dump c01-setup; shot c01-setup
  wait_text "aiSetup.sheet|aiSetup.allow" 10 && pass "Turn on AI… opens the setup sheet" || fail "the setup sheet"
  sleep 1
  press "Allow AI to read case documents you permit" && pass "Allow pressed in the setup sheet" || fail "Allow in the setup sheet"
  sleep 3; close_sheets
else fail "no Turn on AI… control"; fi
dump c02-after-setup; shot c02-after-setup
texts | grep -E "credits left|online.creditMeter" | head -3

# Ask in the case → consent sheet
click_id case.ask.open; sleep 2; focus_id ask.question || true
typed "Was invoice INV-2041 paid twice?"; keycode 36 2
if wait_text "Let the AI read|caseRead.destination|Allow for this case" 180; then
  sleep 2; pass "the once-per-case permission sheet appears"; dump c03-consent; shot consent-sheet
  press "Not now"; sleep 2
  if wait_text "have not allowed the AI|search results" 60; then pass "Not now: search results, nothing sent"; else fail "Not now result"; fi
  sleep 2; dump c04-not-now; shot consent-not-now
  click_id case.ask.done || keycode 53 1; sleep 2; close_sheets
  click_id case.ask.open; sleep 2; focus_id ask.question || true
  typed "Who approved the payment to Dalmia Traders?"; keycode 36 2
  if wait_text "Allow for this case" 180; then
    pass "the sheet asks again after Not now"; press "Allow for this case"; sleep 2
    wait_text "Walk simulation|nothing sent|Confidence:" 90 && pass "Allow: the send goes ahead, stopped by the walk simulation" || fail "Allow result"
    sleep 2; dump c05-allowed; shot consent-allowed
  else fail "no second sheet"; dump c05-nosheet; shot c05-nosheet; fi
  click_id case.ask.done || keycode 53 1; sleep 2; close_sheets
else fail "no permission sheet"; dump c03-nosheet; shot c03-nosheet; fi
# meter in Settings ▸ Online
key 9 3; click_id settings.group.online; sleep 2; dump c06-settings-online; shot credit-meter
texts | grep -oE "[0-9,]+ of [0-9,]+ credits left[^|]*" | head -1
quit_app

# Plan picker with no plan
[ "${SKIP_PLANS:-0}" = 1 ] && { echo "$passes passed, $fails failed"; exit 0; }
WALK_PLAN= launch_app
click_id workProfile.persona.investigator; sleep 1; click_id workProfile.save || click_id workProfile.later; sleep 2; close_sheets
dump p00-home; shot p00-home
press "See plans" || press "See plans…" || press "Choose a plan…" || true
sleep 5; dump p01-plans; shot plan-picker
quit_app
echo "$passes passed, $fails failed"
