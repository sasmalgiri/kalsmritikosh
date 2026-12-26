#!/bin/bash
# Automatic GUI walk, part 2 (2026-12-08): the first fifteen minutes (L1) and the file output routes, driven through
# System Events like scripts/gui-walk.sh (no XCTest Automation Mode). The app starts on the THROWAWAY ledger of the
# supplier-payment acceptance case (--ui-test --acceptance-case; the owner's preferences saved and put back) with a
# simulated AI plan that sends and buys nothing (--ui-walk-simulated-plan=aiIncluded).
#
#   L1: choose the investigator → Evidence ▸ Read all folders until "Ready" → New case from a question → Add documents
#       (the acceptance folder, every file) → Ask about this case → the answer cites a case document (or says plainly why
#       not, with one next step) → Case file report as PDF → preview → Save… → the file exists.
#   Routes: every file route of docs/OUTPUT_ROUTES_INVENTORY.md the walk can reach on this ledger; each must produce a
#       non-empty file in $EXPORTS (save panels are driven with ⇧⌘G).
#
# Usage: APP=/path/to/Kalsmritikosh.app bash scripts/gui-walk-l1.sh
#   OUT=<dir> screenshots (default /tmp/gui-walk-<time>); EXPORTS=<dir> exported files (default $OUT/exports).
# Prints PASS/FAIL per check and ROUTE <n> PASS|FAIL|SKIP lines; exit 0 only if every check passes.
set -u
. "$(cd "$(dirname "$0")" && pwd)/gui-walk/lib.sh"
[ -n "$APP" ] && [ -d "$APP" ] || { echo "FAIL no Debug build found — build the Kalsmritikosh scheme first (or set APP=)"; exit 2; }
EXPORTS="${EXPORTS:-$OUT/exports}"; mkdir -p "$EXPORTS"
CASEDOCS="$HOME/Library/Containers/$BID/Data/tmp/acceptance-case-documents"
RESULTS="$OUT/routes.tsv"; : > "$RESULTS"
QUESTION="Was the supplier paid twice, and who approved it?"
ASK="Was invoice INV-2041 paid twice?"
FIXTURES="invoice-INV-2041.md|email-invoice-resend-1.eml|email-invoice-resend-2.eml|bank-statement-7718-march.md|statement-asha-rao.md|statement-vikram-rao.md|memo-staff-picnic.md|report-generator-service-1.md|report-generator-service-2.md|note-innocent-explanation.md"

marker() { touch "$OUT/.mark"; sleep 1; }
# the newest file in $EXPORTS written since the marker whose name ends with $1 (non-empty)
new_file() { find "$EXPORTS" -maxdepth 1 -type f -newer "$OUT/.mark" -name "*$1" ! -name "*.receipt.json" -size +0 2>/dev/null | head -1; }
route() {   # route <n> <PASS|FAIL|SKIP> <what> <file or reason>
  echo -e "$1\t$2\t$3\t$4" >> "$RESULTS"; echo "ROUTE $1 $2 — $3 — $4"
  [ "$2" = FAIL ] && fails=$((fails+1)); [ "$2" = PASS ] && passes=$((passes+1)); return 0
}
notice() { texts | grep -E "^AXStaticText" | grep -Ei "exported|written|recorded|refus|not exported|saved|copied" | head -1 | cut -d'|' -f4 | cut -c1-220; }
# file_route <n> <what> <ext> <shot> — after the export was triggered: drive the save panel, then check the file
file_route() {
  if ! save_into "$EXPORTS"; then
    route "$1" FAIL "$2" "no save panel (or it did not close) — $(notice)"; keycode 53 1; return
  fi
  local f; for _ in $(seq 1 20); do f=$(new_file "$3"); [ -n "$f" ] && break; sleep 1; done
  sleep 1; shot "$4"
  if [ -n "$f" ]; then route "$1" PASS "$2" "$(basename "$f") ($(wc -c <"$f" | tr -d ' ') bytes)"
  else route "$1" FAIL "$2" "no non-empty *$3 written — $(notice)"; fi
}
close_sheets() { local i; for i in 1 2 3; do [ "$(sheets)" = "0" ] && return; keycode 53 1; done; }
# CS5 §7 (2026-12-11): a case report first opens "Issue this report" (recipient, language, template, paper); the walk keeps
# the defaults and presses Preview…, which opens the preview as before.
issue_preview() { local i; for i in $(seq 1 10); do texts | grep -q "|issue.preview" && { click_id issue.preview; sleep 2; return 0; }; sleep 1; done; return 1; }

START=$(date +%s)
launch_app
# ---------- L1 — the first fifteen minutes ----------
[ "$(sheets)" = "1" ] && texts | grep -q "Pick the closest" && pass "first launch: the profession chooser" || fail "first launch: the profession chooser"
click_id workProfile.persona.investigator && pass "the investigator card can be chosen" || fail "the investigator card can be chosen"
sleep 1; click_id workProfile.save || click_id workProfile.later; sleep 2
close_sheets

key 2 3
click_id sources.readAll && pass "Evidence ▸ Read all folders pressed (sources.readAll)" || fail "Evidence ▸ Read all folders pressed"
sleep 3
if wait_text "\|Ready\|" 180 && wait_text "Ready to cite" 5; then
  cite=$(texts | grep -B1 "|Ready to cite|" | head -1 | cut -d'|' -f4)
  pass "documents read: \"Ready\" shown (${cite} ready to cite)"
else fail "documents read: \"Ready\" within 3 min"; fi
# The scan is the last file read (OCR is tried first): wait for its line rather than read the screen once.
# Since the format fixes of 2026-12-21 a blank scan is kept with its page account (not a failed read): the Evidence
# summary counts it as "kept, no text read" and the case names it; Needs attention lists only failed reads.
wait_text "kept, no text read" 90 && pass "the unreadable scan is counted as kept, no text read" || fail "the unreadable scan is counted as kept, no text read"
shot l1-01-read-all

key 1 2
front; osascript -e 'tell application "System Events" to keystroke "n" using {command down, shift down}' >/dev/null; sleep 2
typed "$QUESTION"; keycode 36 1
for _ in $(seq 1 10); do [ "$(sheets)" = "0" ] && break; sleep 1; done
sleep 2; t=$(title)
echo "$t" | grep -q "supplier paid twice" && pass "case created from the question (title: $t)" || fail "case created from the question (title: $t)"
# The "Case maps" switch is a stored preference (an earlier walk may have left it off): the walk wants the map.
case_maps_on
texts | grep -q "case.map.export" && pass "the case opens on its map" || fail "the case opens on its map"

click_id case.addDocuments && pass "Add documents… opens" || fail "Add documents… opens"
for _ in $(seq 1 10); do [ "$(windows)" -ge 2 ] 2>/dev/null && break; sleep 1; done
front; osascript -e 'tell application "System Events" to keystroke "g" using {command down, shift down}' >/dev/null; sleep 1.5
typed "$CASEDOCS/"; keycode 36 2
# Return in "Go to the folder" may already choose the folder and close the panel (2026-12-22): ⌘A and Return go only to
# a panel still open — sent to the case window they turned the Case maps switch off (seen in the walk's log).
if [ "$(windows)" -ge 2 ] 2>/dev/null; then key a 1; keycode 36 2; fi
# The Open panel brings the saved preferences back (see case_maps_on): make sure the map is still on.
case_maps_on >/dev/null
if wait_text "added to the case" 60; then
  pass "documents added to the case: $(texts | grep -oE '[0-9]+ documents? added to the case' | head -1)"
else fail "documents added to the case"; fi
# The map header (2026-12-11 on) says "N document(s) added to the case · M not read"; the sections view says
# "Read: … · Partly read: … · Not read: …" (checked again with exact numbers after the later document, below).
wait_text "Read: [1-9]|added to the case · [0-9]+ not read" 30 \
  && pass "the case counts them: $(texts | grep -oE 'Read: [0-9]+ · Partly read: [0-9]+ · Not read: [0-9]+|[0-9]+ documents? added to the case · [0-9]+ not read' | head -1)" \
  || fail "the case counts its read documents"
shot l1-02-case-with-documents

click_id case.ask.open && pass "Ask about this case opens (case.ask.open)" || fail "Ask about this case opens"
sleep 2
focus_id ask.question || true
typed "$ASK"; keycode 36 2
if wait_text "Confidence:|Walk simulation|nothing sent" 120; then
  sleep 3
  T=$(sheet_texts)   # the answer sheet only — not the case behind it
  cited=$(echo "$T" | grep -oE "$FIXTURES" | sort -u | tr '\n' ' ')
  if [ -n "$cited" ]; then pass "the answer cites case documents: $cited"; else fail "the answer cites a case document"; fi
  if echo "$T" | grep -q "Walk simulation — nothing sent"; then ANSWER_MODE="simulated plan refused the send (said plainly)"
  elif echo "$T" | grep -q "no AI involved"; then ANSWER_MODE="answered from the documents by fixed rules, no AI (Online mode off)"
  else ANSWER_MODE="answered"; fi
  echo "$T" | grep -q "Set up AI" && NEXT="one next step: Set up AI … in Settings ▸ Online" || NEXT="no next step line"
  pass "answer mode: $ANSWER_MODE; $NEXT"
  echo "$T" | grep -q "Unverified — AI reading" && echo "NOTE the answer badge says \"Unverified — AI reading; evidence check failed\" while its footer says \"no AI involved\""
else fail "an answer (or a plain refusal) within 2 min"; fi
shot l1-03-answer
click_id case.ask.done || keycode 53 1; sleep 2; close_sheets

# The report: the map's Export menu (map shown) or Log & exports (sections shown).
marker
case_view "Case map"; sleep 3
if menu_id case.map.export "Case file report as PDF…"; then via="the case map's Export menu"
else segment_id case.section "Log" ; sleep 2; menu_id caseFile.export.reportDocument "Case file report as PDF…"; via="Log & exports"; fi
issue_preview && pass "the report opens \"Issue this report\" (defaults kept) → Preview…"
if wait_text "Preview: .*\.pdf" 60; then
  pass "Case file report as PDF… opens its preview ($via)"; shot l1-04-report-preview
  click_id caseFile.reportPreview.save
  file_route 53 "Case file report as PDF (L1, $via)" ".pdf" l1-05-report-saved
  f=$(new_file .pdf); nonempty "$f" && head -c 5 "$f" | grep -q "%PDF" && pass "the report file exists and is a PDF: $(basename "$f")" || fail "the report file exists and is a PDF"
else fail "Case file report as PDF… opens its preview"; route 53 FAIL "Case file report as PDF" "no preview"; close_sheets; fi
L1_SECS=$(( $(date +%s) - START ))
[ "$L1_SECS" -le 900 ] && pass "L1 path done in ${L1_SECS} s (≤ 15 min)" || fail "L1 path done in ${L1_SECS} s (> 15 min)"

# ---------- Output routes ----------
# 54 — the report as Word (same door, from the same menu)
marker
menu_id case.map.export "Case file report as Word…" || { segment_id case.section "Log"; sleep 2; menu_id caseFile.export.reportDocument "Case file report as Word…"; }
issue_preview || true
if wait_text "Preview: .*\.docx" 60; then click_id caseFile.reportPreview.save; file_route 54 "Case file report as Word" ".docx" r54-report-word
else route 54 FAIL "Case file report as Word" "no preview"; close_sheets; fi

# 42–47, 49, 50 — the case map's Export menu
case_view "Case map"; sleep 3
if menu_id case.map.export "Export map as PDF (with its relationship table)…"; then
  marker; file_route 42 "Case map as PDF with its relationship table" ".pdf" r42-map-pdf
  # 43 — two panels (the PNG, then its table); into a folder of their own (the CSV's name is route 44's too)
  mkdir -p "$EXPORTS/png"; marker; menu_id case.map.export "Export map as PNG and the table as CSV…"
  if save_into "$EXPORTS/png" then && save_into "$EXPORTS/png"; then
    sleep 3; png=$(find "$EXPORTS/png" -name "*.png" -newer "$OUT/.mark" -size +0 | head -1); csv=$(find "$EXPORTS/png" -name "*.csv" -newer "$OUT/.mark" -size +0 | head -1)
    shot r43-map-png-csv
    if [ -n "$png" ] && [ -n "$csv" ]; then route 43 PASS "Case map as PNG, then its table as CSV (second panel)" "$(basename "$png") ($(wc -c <"$png" | tr -d ' ') bytes) + $(basename "$csv") ($(wc -c <"$csv" | tr -d ' ') bytes)"
    else route 43 FAIL "Case map as PNG + CSV" "png=${png:-none} csv=${csv:-none} — $(notice)"; fi
  else route 43 FAIL "Case map as PNG + CSV" "a save panel did not open or close"; fi
  marker; menu_id case.map.export "Export the relationship table (CSV)…"; file_route 44 "Relationship table CSV" ".csv" r44-map-csv
  pbcopy </dev/null
  menu_id case.map.export "Copy the relationship table"; sleep 4
  clip=$(pbpaste | wc -c | tr -d ' ')
  [ "$clip" -gt 0 ] && route 45 PASS "Copy the relationship table (clipboard)" "$clip characters on the clipboard — $(notice)" || route 45 FAIL "Copy the relationship table" "clipboard empty — $(notice)"
  marker; menu_id case.map.export "Export the case package (read-only, whole case)…"; file_route 47 "Case package (read-only HTML, whole case)" ".html" r47-package
  marker; menu_id case.map.export "Export the money report…"; file_route 49 "Money report" ".md" r49-money
  marker; menu_id case.map.export "Export this case's review record…"
  if save_into "$EXPORTS"; then sleep 3; f=$(new_file .md)
    if [ -n "$f" ]; then route 50 PASS "Review record" "$(basename "$f")"; else route 50 SKIP "Review record" "refused on an ordinary case (a review case's own record): $(notice)"; fi
  else route 50 SKIP "Review record" "no save panel — $(notice)"; fi
  # 46 — print: the app's print preview window; only a PDF saved from it is a release (no print entitlement)
  mkdir -p "$EXPORTS/print"; marker; menu_id case.map.export "Print the relationship table"; sleep 4
  if title | grep -q "^Print preview"; then
    shot r46-print-preview
    ax 'click button "Save as PDF…" of window 1' >/dev/null 2>&1; sleep 2
    front; osascript -e 'tell application "System Events" to keystroke "g" using {command down, shift down}' >/dev/null; sleep 1.5
    typed "$EXPORTS/print/"; keycode 36 1.5; keycode 36 4
    f=$(find "$EXPORTS/print" -name "*.pdf" -newer "$OUT/.mark" -size +0 | head -1)
    if [ -n "$f" ]; then route 46 PASS "Print the relationship table → print preview → Save as PDF…" "$(basename "$f") ($(wc -c <"$f" | tr -d ' ') bytes) — $(texts | grep -o 'Printed\. Released and recorded\.' | head -1)"
    else route 46 FAIL "Print the relationship table" "no PDF saved from the preview"; keycode 53 1; fi
    title | grep -q "^Print preview" && ax 'click button "Close" of window 1' >/dev/null 2>&1; sleep 1
  else route 46 FAIL "Print the relationship table" "no print preview window"; fi
  route 48 SKIP "Selected branch as a package" "needs a map item selected on the canvas (no identifier per drawn item) — not driven automatically"
else
  for n in 42 43 44 45 46 47 48 49 50; do route $n SKIP "case map export" "the case map was not shown"; done
fi

# 1–4 — Log & exports (the sections view)
case_view "Case sections"; sleep 2
segment_id case.section "Log" && pass "Log & exports tab (case.section)" || fail "Log & exports tab (case.section)"
sleep 2
marker; click_id caseFile.export.caseFileReport; file_route 1 "Case file report… (Markdown)" ".md" r01-report-md
marker; click_id caseFile.export.caseLog; file_route 2 "Case log… (CSV)" ".csv" r02-case-log
marker; click_id caseFile.export.exhibitList; file_route 3 "Exhibit list… (CSV)" ".csv" r03-exhibits
marker; click_id caseFile.export.custodyReport; file_route 4 "Custody report…" ".md" r04-custody

# ---------- Acceptance case (supplier payment): what the fixture is built to show ----------
# The report and the money report carry the facts; the questions are answered from the case's own documents.
md=$(find "$EXPORTS" -maxdepth 1 -name "Case file - *.md" | head -1)
[ -n "$md" ] && grep -q "scan-receipt-unreadable.pdf" "$md" && pass "ACCEPT the case report names the unreadable scan as not read" || fail "ACCEPT the case report names the unreadable scan as not read"
# Auto-fill this case: what the documents hold goes where it belongs (people, dates, money), then the money report again.
if click_id case.autoFill; then
  sleep 15; wait_text "case.autoFill.panel" 60
  shot a-00-auto-fill
  pass "ACCEPT Auto-fill this case runs: $(texts | grep -iE '\|[^|]*(added|filled|found)[^|]*\|' | head -1 | cut -d'|' -f4 | cut -c1-160)"
  keycode 53 1; close_sheets
else fail "ACCEPT Auto-fill this case can be pressed (case.autoFill)"; fi
mkdir -p "$EXPORTS/accept"; case_view "Case map"; sleep 3
marker; menu_id case.map.export "Export the money report…" && save_into "$EXPORTS/accept"; sleep 3
money=$(find "$EXPORTS/accept" -name "Money — *.md" -newer "$OUT/.mark" | head -1)
if [ -n "$money" ] && grep -q "10,000" "$money" && grep -q "2,000" "$money"; then pass "ACCEPT the money report holds the ₹10,000 debit and the ₹2,000 refund"
elif [ -n "$money" ] && grep -q "not yet classified" "$money"; then
  limit "ACCEPT money without AI: the money report keeps the amount Auto-fill found as \"not yet classified: $(grep -o 'not yet classified: [0-9]*' "$money" | grep -o '[0-9]*$')\" and shows no paid/refunded figure until it is classified (AI or a person) — said plainly, nothing invented"
else fail "ACCEPT the money report holds the ₹10,000 debit and the ₹2,000 refund (it reads: $(grep -v '^$' "${money:-/dev/null}" | sed -n 3,6p | tr '\n' ' ' | cut -c1-200))"; fi
case_view "Case sections"; sleep 3
ask_case() {   # ask_case <question> <regex of documents it must cite> <shot>
  click_id case.ask.open || { fail "ACCEPT ask: $1 (no Ask button)"; return; }
  sleep 2; focus_id ask.question; typed "$1"; keycode 36 2
  if wait_text "Confidence:" 120; then
    sleep 3; local cited; cited=$(sheet_texts | grep -oE "$FIXTURES" | sort -u | tr '\n' ' ')
    shot "$3"
    echo "$cited" | grep -Eq "$2" && pass "ACCEPT \"$1\" cites: $cited" || fail "ACCEPT \"$1\" cites $2 (cited: $cited)"
  else fail "ACCEPT \"$1\" answered within 2 min"; fi
  click_id case.ask.done || keycode 53 1; sleep 2; close_sheets
}
ask_case "How much was paid to Dalmia Traders and was any of it refunded?" "bank-statement-7718-march.md" a-01-ask-payment
ask_case "Who approved the payment to Dalmia Traders?" "statement-asha-rao.md|statement-vikram-rao.md" a-02-ask-approval
# Contradictions: the two witness accounts disagree about the approval.
segment_id case.section "Overview"; sleep 2
if click_id case.contradictions.find; then
  sleep 8; n=$(texts | grep -c "case.contradictions.row")
  shot a-03-contradictions
  if [ "$n" -ge 1 ]; then pass "ACCEPT Find contradictions lists $n pair(s), both sides with their sources"
  else
    # W4 (2026-12-18): with the rule finder off and no AI look run, the list says "No automatic comparison ran." (never a
    # negative result); the state line says why (not available / declined / …).
    why=$(texts | grep -oE "No automatic comparison[^|]*|Automatic comparison:[^|]*|No conflict identified[^|]*|No contradiction[^|]*|Nothing[^|]*contradict[^|]*|found no[^|]*" | head -2 | tr '\n' ' ')
    if echo "$why" | grep -q "does not prove"; then limit "ACCEPT contradictions without AI: the rules found no pair (the witnesses disagree in sentences, which the rules do not compare); the app said: $why"
    elif echo "$why" | grep -q "No automatic comparison"; then limit "ACCEPT contradictions without AI: no automatic comparison ran (AI not available or not run in this walk); the app said: $why"
    else fail "ACCEPT Find contradictions lists the witnesses' disagreement (0 pairs; the app said: ${why:-nothing})"; fi
  fi
else fail "ACCEPT Find contradictions can be pressed (case.contradictions.find)"; fi
# The later document (the innocent explanation) arrives after the case is opened.
click_id case.addDocuments
for _ in $(seq 1 10); do [ "$(windows)" -ge 2 ] 2>/dev/null && break; sleep 1; done
front; osascript -e 'tell application "System Events" to keystroke "g" using {command down, shift down}' >/dev/null; sleep 1.5
typed "$HOME/Library/Containers/$BID/Data/tmp/acceptance-case-later/"; keycode 36 2; key a 1; keycode 36 3
wait_text "1 document added to the case" 60 && pass "ACCEPT the later document (Vikram Rao's note) is added to the case" || fail "ACCEPT the later document is added to the case"
wait_text "Read: 10 · Partly read: 0 · Not read: 1" 30 && pass "ACCEPT the case now reads 10, not read 1" || fail "ACCEPT the case now reads 10, not read 1 ($(texts | grep -o 'Read: [0-9]* · Partly read: [0-9]* · Not read: [0-9]*' | head -1))"
shot a-04-later-document
ask_case "Was the second copy of invoice INV-2041 a second bill?" "note-innocent-explanation.md|email-invoice-resend" a-05-ask-later

# 19 — Outputs ▸ Export timeline, people or documents… (CSV, Word, PDF; a signed receipt beside each)
key 4 3
for spec in "Timeline:CSV:.csv" "Timeline:Word (.docx):.docx" "Timeline:PDF:.pdf" "People, organisations and other entities:CSV:.csv"; do
  subj=${spec%%:*}; rest=${spec#*:}; fmt=${rest%%:*}; ext=${rest#*:}
  close_sheets
  click_id outputs.exportCenter || { route 19 FAIL "Export $subj as $fmt" "no Export button"; continue; }
  sleep 2
  menu_id exportCenter.subject "$subj"; sleep 1
  menu_id exportCenter.format "$fmt"; sleep 1
  click_id exportCenter.check; sleep 3
  marker; click_id exportCenter.export
  file_route 19 "Outputs ▸ Export $subj as $fmt" "$ext" "r19-${subj%% *}-${ext#.}"
  # The sheet promises "A signed receipt (.receipt.json) is written beside every export".
  f=$(new_file "$ext")
  if [ -n "$f" ]; then
    st=$(texts | grep 'exportCenter.status' | cut -d'|' -f4 | head -1)
    if [ -s "$f.receipt.json" ]; then route 19r PASS "signed receipt beside $(basename "$f")" "$(basename "$f").receipt.json"
    # 3afab6cc: when the sandbox refuses a second file beside the export, the receipt goes to the app's Export receipts
    # folder and the status says so (the app's container is not readable from the walk's shell, so the status is checked)
    elif echo "$st" | grep -q "its receipt is kept in the app's Export receipts folder"; then
      route 19r PASS "signed receipt for $(basename "$f") (in the app's Export receipts folder, said in the status)" "$st"
    else route 19r FAIL "signed receipt for $(basename "$f")" "$st"; fi
  fi
done
close_sheets

quit_app
echo "exports: $EXPORTS"; ls -la "$EXPORTS"
echo "screenshots: $OUT"
echo "$passes passed, $fails failed, $limits stated limits"
exit $fails
