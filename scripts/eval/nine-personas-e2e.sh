#!/bin/bash
# Nine personas, one complex case each, worked through the Mac app with the AI live (owner 2026-12-19: "check with 9
# different cases of each persona complex cases"; one case per persona, scanned pages approved in the run as a person
# would). Companion of docs/evidence/nine-personas-2026-12-19 (documents, questions and keys, committed before the run).
# Derived from scripts/eval/five-cases-live.sh: the persona's own profile is chosen; after the documents are added the
# run opens Overview ▸ "Scan readings to check" and approves each waiting page (whole-page check ticked) before Auto-fill.
#
# Needs: the Debug build, /tmp/nine-cases/<id>/ and /tmp/nine-cases/questions.json (or copy from
# docs/evidence/nine-personas-2026-12-19/cases/), the screen unlocked, the owner's evaluation key.
#
# End-to-end (owner 2026-12-19: "check the whole app is able to do it from start to finish"): after the questions, the
# persona's own work in the case — Find contradictions with the AI look, the persona's report as Markdown and as Word, the
# money report, the case log and exhibit list, and the case at a glance. SKIP_ASK=1 skips the eight questions (for cases
# whose questions already ran).
#
# Usage: [SKIP_ASK=1] bash scripts/eval/nine-personas-e2e.sh [case-id ...]      (default: all nine)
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
export OUT="${OUT:-/tmp/nine-personas-e2e-$(date +%Y%m%d-%H%M%S)}"
. "$ROOT/scripts/gui-walk/lib.sh"
[ -n "$APP" ] && [ -d "$APP" ] || { echo "FAIL no Debug build found — build the Kalsmritikosh scheme first (or set APP=)"; exit 2; }
[ -n "$AXQ" ] || { echo "FAIL the accessibility helper did not build"; exit 2; }
CASES=("$@"); [ ${#CASES[@]} -gt 0 ] || CASES=(p1-investigator p2-lawyer p3-hr p4-forensic p5-siu p6-journalist p7-historian p8-genealogist p9-family)
Q=/tmp/nine-cases/questions.json
[ -s "$Q" ] || { echo "FAIL $Q missing"; exit 2; }

launch_live() {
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
    | grep "^AXStaticText\|^AXButton||Source" | cut -d'|' -f3,4 | sed 's/^|//' | awk '!seen[$0]++' | grep -vxF "$1"
}
sheet_busy() { sheet_texts | grep -q "Reconstructing from your archive\|^AXBusyIndicator"; }
ask_one() {   # ask_one <id> <question> <file>: type into the open Ask sheet, wait for the answer (up to 12 min), append it
  local id="$1" q="$2" file="$3" before t=0
  # Run 3 of 2026-12-17: a question typed while the previous answer was still being written was not sent (Return is
  # ignored while the app is busy) and the next question was appended to it. So: wait until the sheet is idle, clear the
  # field, type, and press Return again if the field still holds the question.
  while sheet_busy && [ "$t" -lt 720 ]; do sleep 5; t=$((t+5)); done
  before=$(sheet_texts | grep -c "ask.answer.copy")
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
    sleep 5; t=$((t+5))
  done
  local w=0
  while answer_lines "$q" | grep -q "^Second AI check: .*under way" && [ "$w" -lt 180 ]; do sleep 5; w=$((w+5)); done
  sleep 3
  {
    echo; echo "### $id — $q"; echo; echo "_answered in about ${t}s_"; echo
    answer_lines "$q" | grep -E "^(AI's conclusion|Investigations Made Easy can't|Search results|No statement|Confidence:|Answer status|Source [0-9]+:|[0-9]+ documents cited|[0-9]+ passages may contradict|Second AI check|\(The AI's conclusion)" \
      | head -24 | sed 's/^/> /'
    [ "$t" -ge 720 ] && echo "> (harness: no answer line within 720 s)"
  } >> "$file"
}

persona_of() {
  case "$1" in
    p1-*) echo investigator ;; p2-*) echo lawyer ;; p3-*) echo compliance ;; p4-*) echo forensicAccountant ;;
    p5-*) echo siu ;; p6-*) echo journalist ;; p7-*) echo researcher ;; p8-*) echo genealogist ;; *) echo individual ;;
  esac
}
approve_scans() {   # approve_scans <id> <file>: Overview ▸ Scan readings to check ▸ Review next; tick the whole-page check, Approve, next page
  local id="$1" file="$2" n=0 tries=0
  # the case opens on its map: the sections (with Overview) are one switch away
  texts | grep -q "Case sections" && { click_id case.map.switch || press "Case sections"; sleep 3; }
  segment_id case.section "Overview" || echo "  (Overview tab not selected)"; sleep 2
  click_id case.scanReadings.refresh || true; sleep 4
  echo "- scan queue before: $(texts | grep -oE '[0-9]+ pages? waiting for your check[^|]*|No page is waiting for your check[^|]*' | head -1)" >> "$file"
  click_id case.scanReadings.reviewNext || { echo "  (no Review next — nothing waiting?)"; shot "$id-00-scan-queue"; return 0; }
  sleep 3; shot "$id-00-scan-review"
  while [ "$tries" -lt 12 ]; do
    tries=$((tries+1))
    sheet_texts | grep -q "scanReview.screen\|Check a scan reading" || break
    # A careful reviewer: the reading is compared with the page and corrected to what the page says (the rendered text
    # of the scan, docs/evidence/nine-personas-2026-12-19/scan-text/<id>.scan.txt), with a reason; then the check is ticked.
    local truth="$ROOT/docs/evidence/nine-personas-2026-12-19/scan-text/$id.scan.txt"
    if [ -s "$truth" ]; then
      sheet_texts | grep -A1 "scanReview.editor" | tail -1 | cut -c1-80 > /dev/null
      focus_id scanReview.editor || mouse scanReview.editor || true
      pbcopy < "$truth"
      front; osascript -e 'tell application "System Events" to keystroke "a" using command down' >/dev/null; sleep 0.5
      osascript -e 'tell application "System Events" to keystroke "v" using command down' >/dev/null; sleep 1
      fill scanReview.editReason "Corrected against the original page" >/dev/null 2>&1 || true
    fi
    click_id scanReview.confirm || press "I compared the whole page with the original, including anything the reading left out" || true; sleep 1
    click_id scanReview.approve || press "Approve" || press "Approve correction" || true; sleep 4
    if sheet_texts | grep -q "Approved — this page"; then n=$((n+1)); echo "  scan page approved ($n)"; else
      echo "  (scan approve: no confirmation) $(sheet_texts | grep -A1 scanReview.error | tail -1 | cut -c1-160)"; fi
    shot "$id-00-scan-approved-$tries"
    click_id scanReview.next 2>/dev/null && sleep 2 && sheet_texts | grep -q "Scan reading · Unverified" && continue
    break
  done
  click_id scanReview.close || keycode 53 1; sleep 2
  click_id case.scanReadings.refresh || true; sleep 3
  echo "- scan pages approved in the run: $n; queue after: $(texts | grep -oE '[0-9]+ pages? waiting for your check[^|]*|No page is waiting for your check[^|]*' | head -1)" >> "$file"
}

report_name() {
  case "$1" in
    investigator) echo "Case file report" ;; lawyer) echo "Matter report" ;; compliance) echo "Investigation report" ;;
    forensicAccountant) echo "Engagement report" ;; siu) echo "Claim file report" ;; journalist) echo "Story verification file" ;;
    researcher) echo "Research report" ;; genealogist) echo "Proof report" ;; *) echo "My file" ;;
  esac
}
issue_preview() { local i; for i in $(seq 1 10); do texts | grep -q "|issue.preview" && { click_id issue.preview; sleep 2; return 0; }; sleep 1; done; return 1; }
saved_new() { find "$1" -maxdepth 1 -type f -newer "$OUT/.mark" ! -name "*.receipt.json" -size +0 2>/dev/null | head -1; }
e2e_work() {   # e2e_work <id> <file>: the persona's work after the questions
  local id="$1" file="$2" ex="$OUT/$1/exports" state rows f rn
  mkdir -p "$ex"
  echo >> "$file"; echo "## The rest of the work" >> "$file"
  texts | grep -q "Case sections" && { click_id case.map.switch || press "Case sections"; sleep 3; }
  segment_id case.section "Overview" || true; sleep 2
  # 1. Find contradictions: the AI look (the rule finder is off), after its estimate
  if click_id case.contradictions.find; then
    sleep 4
    if texts | grep -q "Run the look"; then press "Run the look" || click_id case.contradictions.ai.run; sleep 3; texts | grep -q "Allow for this case" && press "Allow for this case"; fi
    local t=0
    while [ "$t" -lt 600 ]; do
      texts | grep -qE "Automatic comparison: (completed|incomplete|failed|blocked|stopped|declined|not available|out of date)" && break
      sleep 10; t=$((t+10))
    done
    state=$(texts | grep -oE "Automatic comparison: [^|]*" | head -1)
    rows=$(texts | grep -c "case.contradictions.row")
    shot "$id-10-contradictions"
    echo "- contradictions (AI look, ${t}s): ${state:-no state line}; listed: $rows" >> "$file"
    texts | grep -E "^AXStaticText" | grep -iE "conflict|contradict|disagree" | cut -d'|' -f4 | grep -v "^$" | head -8 | sed 's/^/  > /' >> "$file"
  else echo "- contradictions: Find contradictions could not be pressed" >> "$file"; fi
  close_sheets
  # 2. The case at a glance (what can I show, what could change it, next step)
  echo "- at a glance: $(texts | grep -E '^AXStaticText' | cut -d'|' -f4 | grep -A1 -E '^What (can I show|could change the answer|should I do next)\?' | grep -vE '^--$' | paste -sd' ' - | cut -c1-600)" >> "$file"
  shot "$id-11-overview"
  # 3. Reports and records from Log & exports
  segment_id case.section "Log" || true; sleep 2
  touch "$OUT/.mark"; sleep 1; click_id caseFile.export.caseFileReport && save_into "$ex" >/dev/null 2>&1; sleep 3
  f=$(saved_new "$ex"); echo "- report (Markdown): ${f:+$(basename "$f") $(wc -c <"$f" | tr -d ' ') bytes}${f:-not written}" >> "$file"
  rn=$(report_name "$persona_id")
  touch "$OUT/.mark"; sleep 1
  if menu_id caseFile.export.reportDocument "Case file report as Word…"; then issue_preview || true
    for _ in $(seq 1 30); do texts | grep -q "caseFile.reportPreview.save" && break; sleep 2; done
    click_id caseFile.reportPreview.save && save_into "$ex" >/dev/null 2>&1; sleep 4
    f=$(find "$ex" -maxdepth 1 -name "*.docx" -newer "$OUT/.mark" -size +0 | head -1)
    echo "- report (Word, \"$rn as Word…\"): ${f:+$(basename "$f") $(wc -c <"$f" | tr -d ' ') bytes}${f:-not written}" >> "$file"
    [ -n "$f" ] && unzip -p "$f" word/document.xml 2>/dev/null | sed -e 's/<\/w:p>/\n/g' -e 's/<[^>]*>//g' > "$ex/report-word.txt"
  else echo "- report (Word): the menu item \"$rn as Word…\" was not found" >> "$file"; fi
  close_sheets
  touch "$OUT/.mark"; sleep 1; click_id caseFile.export.caseLog && save_into "$ex" >/dev/null 2>&1; sleep 2
  f=$(saved_new "$ex"); echo "- case log (CSV): ${f:+$(basename "$f") $(wc -l <"$f" | tr -d ' ') lines}${f:-not written}" >> "$file"
  touch "$OUT/.mark"; sleep 1; click_id caseFile.export.exhibitList && save_into "$ex" >/dev/null 2>&1; sleep 2
  f=$(saved_new "$ex"); echo "- exhibit list (CSV): ${f:+$(basename "$f") $(wc -l <"$f" | tr -d ' ') lines}${f:-not written}" >> "$file"
  shot "$id-12-log"
}

for cid in "${CASES[@]}"; do
  dir="/tmp/nine-cases/$cid"; [ -d "$dir" ] || { echo "FAIL no documents at $dir"; continue; }
  title=$(python3 -c "import json;print(json.load(open('$Q'))['$cid']['title'])")
  mkdir -p "$OUT/$cid"; file="$OUT/$cid/answers.md"
  { echo "# $cid — $title"; echo; echo "Run $(date '+%Y-%m-%d %H:%M'), Debug build, disposable ledger, AI live on the owner's own key."; } > "$file"
  echo "===== $cid ====="
  launch_live
  persona_id=$(persona_of "$cid")
  click_id "workProfile.persona.$persona_id" || echo "  (persona card $persona_id not clicked)"; sleep 1; click_id workProfile.save || click_id workProfile.later; sleep 2; close_sheets
  size_window 1440 900 >/dev/null 2>&1 || true
  online_on || { echo "FAIL $cid: Online not on"; quit_app; continue; }
  key 1 2; front; osascript -e 'tell application "System Events" to keystroke "n" using {command down, shift down}' >/dev/null; sleep 2
  typed "$title"; keycode 36 1
  for _ in $(seq 1 10); do [ "$(sheets)" = "0" ] && break; sleep 1; done; sleep 2
  texts | grep -q "|0|case.map.preview" && click_id case.map.preview && sleep 2
  click_id case.addDocuments || { echo "FAIL $cid: Add documents"; quit_app; continue; }
  for _ in $(seq 1 10); do [ "$(windows)" -ge 2 ] 2>/dev/null && break; sleep 1; done
  front; osascript -e 'tell application "System Events" to keystroke "g" using {command down, shift down}' >/dev/null; sleep 1.5
  typed "$dir/"; keycode 36 2; key a 1; keycode 36 2
  # Files from outside the library: the import asks once whether the AI may label passages and write summary cards
  # (the investigator's AI path says yes; about $0.08 for 30 KB). The INV-104 run never saw this sheet — its documents
  # were already read from the library folder.
  for _ in $(seq 1 20); do
    if sheet_texts | grep -q "Use AI while importing"; then press "Use AI for this import" && echo "import with AI allowed"; break; fi
    texts | grep -q "added to the" && break
    sleep 1
  done
  if wait_text "added to the" 180; then echo "documents added"; else
    echo "FAIL $cid: the documents were not added (no 'added to the case' line) — case skipped"; shot "$cid-00-add-failed"; quit_app; continue
  fi
  # the import's reading (and the AI's labelling) finishes before Auto-fill is asked
  for _ in $(seq 1 30); do texts | grep -q "not read\|Reading your files" && sleep 5 || break; done
  sleep 10; shot "$cid-01-case"
  echo "- persona: $persona_id" >> "$file"
  echo "- intake: $(texts | grep -oE '[0-9]+ documents? (was |were )?added to the [^|]*' | head -1)" >> "$file"
  approve_scans "$cid" "$file"
  # Auto-fill with the once-per-case permission; wait until the progress line is gone
  click_id case.autoFill && sleep 4 && press "Allow for this case" && echo "auto-fill allowed"
  # Wait for Auto-fill's own result line (runs 1–3 read it while "Auto-filling the case… 0/4" was still showing).
  for i in $(seq 1 60); do sleep 10; texts | grep -q "Auto-filled\|Auto-fill found nothing\|Auto-fill stopped" && break; done
  echo "  auto-fill waited $((i*10))s"
  sleep 3; shot "$cid-02-autofill"
  echo "- auto-fill: $(texts | grep -oE 'Auto-fill(ed| found)[^|]*' | head -1)" >> "$file"
  echo >> "$file"; echo "## Questions" >> "$file"
  if [ -z "${SKIP_ASK:-}" ]; then
  click_id case.ask.open || { echo "FAIL $cid: Ask"; quit_app; continue; }
  sleep 2
  n=$(python3 -c "import json;print(len(json.load(open('$Q'))['$cid']['questions']))")
  for i in $(seq 0 $((n-1))); do
    qid=$(python3 -c "import json;print(json.load(open('$Q'))['$cid']['questions'][$i]['id'])")
    qt=$(python3 -c "import json;print(json.load(open('$Q'))['$cid']['questions'][$i]['text'])")
    echo "  $qid …"
    ask_one "$qid" "$qt" "$file"
    shot "$cid-q-$qid"
  done
  # the whole conversation as the sheet holds it, so every answer can be read back whatever the moment of capture
  sheet_texts > "$OUT/$cid/sheet-dump.txt" 2>/dev/null
  click_id case.ask.done || keycode 53 1; sleep 1
  fi
  e2e_work "$cid" "$file"
  # the money report, when the case has money figures (the rule export; AI not involved)
  mkdir -p "$OUT/$cid/exports"
  texts | grep -q "Case map" && { click_id case.map.switch; sleep 3; }
  if menu_id case.map.export "Export the money report…" 2>/dev/null; then save_into "$OUT/$cid/exports" >/dev/null 2>&1 || true; fi
  key 9 3; click_id settings.group.online; sleep 1
  echo >> "$file"; echo "- spend after this case (Settings ▸ Online): $(texts | grep -o 'This month: about [^(]*' | head -1)" >> "$file"
  quit_app
  echo "done: $file"
done
echo "results: $OUT"
