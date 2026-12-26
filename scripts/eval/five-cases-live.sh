#!/bin/bash
# Five solved cases, five subjects, worked through the Mac app with the AI live (owner 2026-12-17: "check with more
# cases, each different, five different cases in different subjects"). Companion of docs/evidence/five-cases-2026-12-17.
#
# For each case: a fresh disposable ledger (--ui-test --acceptance-case), the investigator profile, Online with the owner's
# own key (DEBUG option --ui-walk-own-key-from-env; the key is read from the file below into the launch environment only),
# a new case from the case title, the case's documents added from /tmp/five-cases/<id>/, Auto-fill, then the eight
# questions of the evaluation suite asked one after another in Ask about this case; every answer is written to
# $OUT/<id>/answers.md with its evidence line. Nothing is written to the Keychain; the key file is the owner's to delete.
#
# Needs: the Debug build (Xcode), /tmp/five-cases/<id>/ and /tmp/five-cases/questions.json (made by the session of
# 2026-12-17; re-create with `cp -R KalsmritikoshTests/Fixtures/AgentEval*/<id> /tmp/five-cases/`), the screen unlocked,
# and the key at $KEY_FILE (default ~/CaseBench/.eval-key). Cost: about $1.5–2.5 per case on Opus 5.5.
#
# Usage: bash scripts/eval/five-cases-live.sh [case-id ...]      (default: all five)
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
KEY_FILE="${KEY_FILE:-$HOME/CaseBench/.eval-key}"
# The owner's evaluation key: the keychain item `kalsmritikosh.eval-key` (account `eval`, kept permanently — owner
# 2026-12-17), else the key file. Read into a variable only; never echoed, never written anywhere.
read_key() {
  if [ -s "$KEY_FILE" ]; then tr -d '[:space:]' < "$KEY_FILE"; return; fi
  security find-generic-password -a eval -s kalsmritikosh.eval-key -w 2>/dev/null | tr -d '[:space:]'
}
[ -n "$(read_key)" ] || { echo "FAIL no evaluation key: neither the keychain item kalsmritikosh.eval-key nor $KEY_FILE"; exit 2; }
export OUT="${OUT:-/tmp/five-cases-run-$(date +%Y%m%d-%H%M%S)}"
. "$ROOT/scripts/gui-walk/lib.sh"
[ -n "$APP" ] && [ -d "$APP" ] || { echo "FAIL no Debug build found — build the Kalsmritikosh scheme first (or set APP=)"; exit 2; }
[ -n "$AXQ" ] || { echo "FAIL the accessibility helper did not build"; exit 2; }
# CASE_ROOT: the folder of the cases and their questions.json (default /tmp/five-cases; the subject cases of 2026-12-22:
# CASE_ROOT=/tmp/subject-cases, made by scripts/eval/subject_cases.py — every case listed there is run by default).
CASE_ROOT="${CASE_ROOT:-/tmp/five-cases}"
Q="$CASE_ROOT/questions.json"
CASES=("$@")
if [ ${#CASES[@]} -eq 0 ]; then
  if [ "$CASE_ROOT" = /tmp/five-cases ]; then CASES=(new8-safety real3-jfk us7-evridiki new9-visa new9-insider)
  else read -r -a CASES <<< "$(python3 -c "import json;print(' '.join(sorted(json.load(open('$Q')))))")"; fi
fi
[ -s "$Q" ] || { echo "FAIL $Q missing"; exit 2; }

# 2026-12-22: the Mac locked mid-run and the harness typed into the lock screen's password field. Never type while the
# screen is locked: wait (the run keeps the display awake with caffeinate, so this is the person locking it).
screen_locked() { ioreg -n Root -d1 -a 2>/dev/null | grep -A1 CGSSessionScreenIsLocked | grep -q "<true/>"; }
wait_unlocked() { local w=0; while screen_locked; do [ "$w" = 0 ] && echo "  (screen locked — waiting)"; w=1; sleep 30; done; }
launch_live() {
  wait_unlocked
  quit_app
  local k; k=$(read_key)
  open -n --env KALS_WALK_OWN_KEY="$k" "$APP" --args --ui-test --acceptance-case --ui-walk-simulated-plan=aiIncluded --ui-walk-own-key-from-env
  local i; for i in $(seq 1 30); do [ "$(windows)" -ge 1 ] 2>/dev/null && break; sleep 1; done; sleep 6
}
close_sheets() { local i; for i in 1 2 3; do [ "$(sheets)" = "0" ] && return; keycode 53 1; done; }
online_on() {   # Settings ▸ Online: the own key, the terms, Turn on AI (idempotent: a later launch keeps the choice)
  key 9 3; click_id settings.group.online; sleep 2
  texts | grep -q "^AXRadioButton||Private|1" && { press "Online (your own key)"; sleep 2; }
  texts | grep -q "commercial API terms, and I may send this case material to it|0" && { press "My Anthropic account is on the commercial API terms, and I may send this case material to it"; sleep 1; }
  if texts | grep -q "Turn on AI…"; then press "Turn on AI…"; sleep 3; press "Allow AI to read case documents you permit"; sleep 3; fi
  texts | grep -q "Online mode is off" && { echo "FAIL Online mode is still off"; return 1; }
  return 0
}
answer_lines() {   # the sheet's text after the question <q> (its answer and evidence lines), one per line
  sheet_texts | grep -v "^AXGroup|||\|^AXImage|||\|^AXScrollBar\|^AXValueIndicator\|^AXButton||Help for" \
    | awk -v q="$1" 'index($0, "AXStaticText|||" q)==1 {p=1} p' \
    | grep "^AXStaticText\|^AXButton||Source" | cut -d'|' -f3,4 | sed 's/^|//; s/^(Stopped early:[^)]*) *//' | awk '!seen[$0]++' | grep -vxF "$1"
}
# Subject cases (2026-12-22): the question's own bubble can scroll out of the accessibility tree (a lazy list), so an
# answer is also recognised as the newest answer block on the sheet once it differs from the one before the question.
ANSWER_START='^(AI.s conclusion|Investigations Made Easy can.t|Search results|[(]The AI.s conclusion|No statement|The AI.s reading could not be confirmed)'
last_answer() {   # the sheet's lines from the newest answer start to the end
  sheet_texts | grep -v "^AXGroup|||\|^AXImage|||\|^AXScrollBar\|^AXValueIndicator\|^AXButton||Help for" \
    | grep "^AXStaticText\|^AXButton||Source" | cut -d'|' -f3,4 | sed 's/^|//; s/^(Stopped early:[^)]*) *//' | awk '!seen[$0]++' \
    | awk -v re="$ANSWER_START" '$0 ~ re {buf=""; on=1} on {buf=buf $0 "\n"} END {printf "%s", buf}'
}
sheet_busy() { sheet_texts | grep -q "Reconstructing from your archive\|^AXBusyIndicator"; }
ask_one() {   # ask_one <id> <question> <file>: type into the open Ask sheet, wait for the answer (up to 12 min), append it
  local id="$1" q="$2" file="$3" before t=0
  # Run 3 of 2026-12-17: a question typed while the previous answer was still being written was not sent (Return is
  # ignored while the app is busy) and the next question was appended to it. So: wait until the sheet is idle, clear the
  # field, type, and press Return again if the field still holds the question.
  while sheet_busy && [ "$t" -lt 720 ]; do sleep 5; t=$((t+5)); done
  wait_unlocked
  before=$(sheet_texts | grep -c "ask.answer.copy")
  local prior; prior=$(last_answer | head -1)
  focus_id ask.question || true
  front; osascript -e 'tell application "System Events" to keystroke "a" using command down' >/dev/null 2>&1; keycode 51 0.3
  typed "$q"; keycode 36 2
  sleep 2; "$AXQ" dump 2>/dev/null | grep "^AXTextField" | grep "ask.question" | grep -qF "$q" && { echo "    (resending $id)"; keycode 36 2; }
  # The sheet keeps only the latest answers in the accessibility tree (a lazy list), so a count of answers stops rising
  # and every question waited for the cap (the 540 s / 720 s of runs 1–3 were the harness, not the app). Done = this
  # question's text is in the sheet with an answer line after it and nothing busy; then up to 3 min more for the second
  # AI check to finish, so the captured text is final.
  t=0
  while [ "$t" -lt 720 ]; do
    answer_lines "$q" | grep -qE "^(AI's conclusion|Investigations Made Easy can't|Search results|\(The AI's conclusion|No statement)" && ! sheet_busy && break
    [ "$t" -ge 10 ] && ! sheet_busy && [ -n "$(last_answer | head -1)" ] && [ "$(last_answer | head -1)" != "$prior" ] && { byLast=1; break; }
    sleep 5; t=$((t+5))
  done
  # the question's answer lines; the newest answer block when the question's bubble is not in the tree
  lines_for() { local l; l=$(answer_lines "$q"); echo "$l" | grep -qE "$ANSWER_START" && echo "$l" || last_answer; }
  local w=0
  while lines_for | grep -q "^Second AI check: .*under way" && [ "$w" -lt 180 ]; do sleep 5; w=$((w+5)); done
  sleep 3
  {
    echo; echo "### $id — $q"; echo; echo "_answered in about ${t}s_"; echo
    lines_for | grep -E "^(AI's conclusion|The AI's reading could not be confirmed|Investigations Made Easy can't|Search results|No statement|Confidence:|Answer status|Source [0-9]+:|[0-9]+ documents cited|[0-9]+ passages may contradict|Second AI check|\(The AI's conclusion)" \
      | head -24 | sed 's/^/> /'
    [ "$t" -ge 720 ] && echo "> (harness: no answer line within 720 s)"
  } >> "$file"
}

# REVIEW=1 (the subject cases, 2026-12-22): the investigator's own step before asking — every machine reading waiting
# in "Scan readings to check" (scans, photos, handwriting, recordings) is approved AS READ, unedited, so a misreading flows
# into the answers and is measured there. The reading each approval took is written to $OUT/<id>/readings.txt.
review_all() {   # review_all <id>
  local id="$1" log="$OUT/$1/readings.txt" i n=0 page last="" seen=""
  case_view "Case sections" >/dev/null 2>&1; sleep 3
  for i in $(seq 1 30); do
    # "Review next" opens the first reading still waiting; approve it as read, close, and go again until none waits
    # (inside the review screen "Next page" did not lead to the next waiting reading after an approval).
    click_id case.scanReadings.refresh; sleep 2
    click_id case.scanReadings.reviewNext || break
    sleep 4
    page=$(sheet_texts | grep "scanReview.page" | cut -d'|' -f4 | head -1)
    sheet_texts | grep -q "|0 waiting|" && { click_id scanReview.close || keycode 53 1; sleep 2; break; }
    [ "$page" = "$last" ] && { echo "  (still waiting after approval and hold: $page)"; echo "    not approved: $page" >> "$log"; click_id scanReview.close || keycode 53 1; sleep 2; break; }
    last="$page"
    { echo "=== $page"; sheet_texts | grep "scanReview.risk\|^AXTextArea" | cut -d'|' -f4 | cut -c1-1500; echo; } >> "$log"
    sheet_texts | grep "scanReview.confirm" | grep -q "|1|" || click_id scanReview.confirm; sleep 1
    if sheet_texts | grep -q "Unresolved marks"; then
      # The reviewer settles each mark against the original; here: the reader's own guess is accepted ("[uncertain: P.]"
      # → "P."), an [illegible] / [inaudible] gap is dropped, and the page is retyped that way (logged as a correction).
      local fixed
      fixed=$(sheet_texts | grep "^AXTextArea" | head -1 | cut -d'|' -f4 | python3 -c "import re,sys; t=sys.stdin.read().strip(); t=re.sub(r'\[uncertain:\s*([^\]]*)\]', r'\1', t); t=re.sub(r'\[(illegible|inaudible)[^\]]*\]', '', t); print(re.sub(r'  +', ' ', t))")
      echo "    marks resolved by accepting the reader's guess" >> "$log"
      mouse scanReview.editor; sleep 1; key a 0.5; keycode 51 0.5
      front; osascript -e 'on run argv' -e 'tell application "System Events" to keystroke (item 1 of argv)' -e 'end run' "$fixed" >/dev/null 2>&1; sleep 2
    fi
    click_id scanReview.approve && sleep 4
    if ! sheet_texts | grep -q "Approved — this page"; then
      # still not approvable: held with a reason, so "Review next" moves on
      fill "Reason to hold" "Harness: could not be approved as read" >/dev/null 2>&1; press "Hold" && sleep 3
    fi
    if sheet_texts | grep -q "Approved — this page"; then n=$((n+1)); seen="$seen$page; "; else
      echo "    not approved: $(sheet_texts | grep -i 'unresolved\|not saved\|error' | cut -d'|' -f4 | head -2 | tr '\n' ' ')" >> "$log"; fi
    click_id scanReview.close || keycode 53 1; sleep 2
  done
  echo "- review: $n readings approved as read ($seen)" >> "$OUT/$id/answers.md"
  case_view "Case map" >/dev/null 2>&1; sleep 2
}

for cid in "${CASES[@]}"; do
  dir="$CASE_ROOT/$cid"; [ -d "$dir" ] || { echo "FAIL no documents at $dir"; continue; }
  title=$(python3 -c "import json;print(json.load(open('$Q'))['$cid']['title'])")
  mkdir -p "$OUT/$cid"; file="$OUT/$cid/answers.md"
  { echo "# $cid — $title"; echo; echo "Run $(date '+%Y-%m-%d %H:%M'), Debug build, disposable ledger, AI live on the owner's own key."; } > "$file"
  echo "===== $cid ====="
  launch_live
  # the case's profession (the subject cases name one per case; the five cases are the investigator's)
  persona=$(python3 -c "import json;print(json.load(open('$Q'))['$cid'].get('persona','investigator'))")
  echo "- profession: $persona" >> "$file"
  click_id "workProfile.persona.$persona" || true; sleep 1; click_id workProfile.save || click_id workProfile.later; sleep 2; close_sheets
  size_window 1440 900 >/dev/null 2>&1 || true
  online_on || { echo "FAIL $cid: Online not on"; quit_app; continue; }
  key 1 2; front; osascript -e 'tell application "System Events" to keystroke "n" using {command down, shift down}' >/dev/null; sleep 2
  typed "$title"; keycode 36 1
  for _ in $(seq 1 10); do [ "$(sheets)" = "0" ] && break; sleep 1; done; sleep 2
  case_maps_on
  click_id case.addDocuments || { echo "FAIL $cid: Add documents"; quit_app; continue; }
  for _ in $(seq 1 10); do [ "$(windows)" -ge 2 ] 2>/dev/null && break; sleep 1; done
  front; osascript -e 'tell application "System Events" to keystroke "g" using {command down, shift down}' >/dev/null; sleep 1.5
  typed "$dir/"; keycode 36 2; key a 1; keycode 36 2
  # Files from outside the library: the import asks once whether the AI may label passages and write summary cards
  # (the investigator's AI path says yes; about $0.08 for 30 KB). The INV-104 run never saw this sheet — its documents
  # were already read from the library folder.
  for _ in $(seq 1 20); do
    if sheet_texts | grep -q "Use AI while importing"; then press "Use AI for this import" && echo "import with AI allowed"; break; fi
    texts | grep -q "added to the case" && break
    sleep 1
  done
  if wait_text "added to the case" 180; then echo "documents added"; else
    echo "FAIL $cid: the documents were not added (no 'added to the case' line) — case skipped"; shot "$cid-00-add-failed"; quit_app; continue
  fi
  # the import's reading (and the AI's labelling) finishes before Auto-fill is asked
  for _ in $(seq 1 30); do texts | grep -q "not read\|Reading your files" && sleep 5 || break; done
  sleep 10; shot "$cid-01-case"
  echo "- intake: $(texts | grep -oE '[0-9]+ documents? added to the case[^|]*' | head -1)" >> "$file"
  # Auto-fill with the once-per-case permission; wait until the progress line is gone
  click_id case.autoFill && sleep 4 && press "Allow for this case" && echo "auto-fill allowed"
  # Wait for Auto-fill's own result line (runs 1–3 read it while "Auto-filling the case… 0/4" was still showing).
  for i in $(seq 1 150); do sleep 10; texts | grep -q "Auto-filled\|Auto-fill found nothing\|Auto-fill stopped" && break; done
  echo "  auto-fill waited $((i*10))s"
  sleep 3; shot "$cid-02-autofill"
  texts > "$OUT/$cid/case-window.txt" 2>/dev/null   # the case window's text after Auto-fill (documents, reading states)
  echo "- auto-fill: $(texts | grep -oE 'Auto-fill(ed| found)[^|]*' | head -1)" >> "$file"
  if [ "${REVIEW:-0}" = 1 ]; then
    # the page job (printed/handwritten check, the AI's reading of flagged pages) finishes before the review
    for _ in $(seq 1 36); do texts | grep -q "AI checking [0-9]* page picture\|AI reading [0-9]* page image" || break; sleep 10; done
    review_all "$cid"; shot "$cid-03-reviewed"
  fi
  echo >> "$file"; echo "## Questions" >> "$file"
  click_id case.ask.open || { echo "FAIL $cid: Ask"; quit_app; continue; }
  sleep 2
  n=$(python3 -c "import json;print(len(json.load(open('$Q'))['$cid']['questions']))")
  # (macOS seq counts down: `seq 0 -1` is "0 -1", so a case with no questions asked two empty ones)
  for i in $( [ "$n" -gt 0 ] && seq 0 $((n-1)) ); do
    qid=$(python3 -c "import json;print(json.load(open('$Q'))['$cid']['questions'][$i]['id'])")
    qt=$(python3 -c "import json;print(json.load(open('$Q'))['$cid']['questions'][$i]['text'])")
    # the app ended (crash or quit): say so and go on to the next case instead of typing into nothing
    [ -n "$(app_pid)" ] || { echo "FAIL $cid: the app is not running before $qid"; echo "- (harness: the app was not running before $qid)" >> "$file"; break; }
    echo "  $qid …"
    ask_one "$qid" "$qt" "$file"
    shot "$cid-q-$qid"
  done
  # the whole conversation as the sheet holds it, so every answer can be read back whatever the moment of capture
  sheet_texts > "$OUT/$cid/sheet-dump.txt" 2>/dev/null
  click_id case.ask.done || keycode 53 1; sleep 1
  # the money report, when the case has money figures (the rule export; AI not involved)
  mkdir -p "$OUT/$cid/exports"
  if menu_id case.map.export "Export the money report…" 2>/dev/null; then save_into "$OUT/$cid/exports" >/dev/null 2>&1 || true; fi
  key 9 3; click_id settings.group.online; sleep 1
  echo >> "$file"; echo "- spend after this case (Settings ▸ Online): $(texts | grep -o 'This month: about [^(]*' | head -1)" >> "$file"
  quit_app
  echo "done: $file"
done
echo "results: $OUT"
