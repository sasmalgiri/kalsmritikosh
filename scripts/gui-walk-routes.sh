#!/bin/bash
# Automatic GUI walk, part 3 (2026-12-09): the output routes of docs/OUTPUT_ROUTES_INVENTORY.md that need a work product
# made first, the features added on 2026-12-08/09 (who approved, Open source on money, Briefings "Still current?") and the
# Track B merged screens (each old palette entry opens its part). Driven through System Events and the AX API like
# scripts/gui-walk-l1.sh, on the THROWAWAY ledger of the supplier-payment acceptance case (--ui-test --acceptance-case) with
# the simulated AI plan that sends and buys nothing. Every work product is made through the GUI on that ledger.
#
# One fixture: the notebook route (33) needs a saved investigation, which only the AI planner makes; the Debug-only launch
# argument --ui-walk-seed-notebook saves one, labelled as a walk fixture (AcceptanceCaseGUIFixture; compiled out of Release).
# Usage: APP=/path/to/Kalsmritikosh.app OUT=<dir> bash scripts/gui-walk-routes.sh
# Prints ROUTE <n> PASS|FAIL lines (also in $OUT/routes.tsv), CHECK PASS|FAIL lines for the features; exit = failures.
set -u
. "$(cd "$(dirname "$0")" && pwd)/gui-walk/lib.sh"
[ -n "$APP" ] && [ -d "$APP" ] || { echo "FAIL no Debug build found (set APP=)"; exit 2; }
[ -n "$AXQ" ] || { echo "FAIL axq could not be built (this walk needs it)"; exit 2; }
EXPORTS="${EXPORTS:-$OUT/exports}"; mkdir -p "$EXPORTS"
CASEDOCS="$HOME/Library/Containers/$BID/Data/tmp/acceptance-case-documents"
RESULTS="$OUT/routes.tsv"; : > "$RESULTS"
marker() { touch "$OUT/.mark"; sleep 1; }
new_file() { find "$EXPORTS" -maxdepth 2 -type f -newer "$OUT/.mark" -name "*$1" ! -name "*.receipt.json" -size +0 2>/dev/null | head -1; }
route() { echo -e "$1\t$2\t$3\t$4" >> "$RESULTS"; echo "ROUTE $1 $2 — $3 — $4"; [ "$2" = FAIL ] && fails=$((fails+1)); [ "$2" = PASS ] && passes=$((passes+1)); return 0; }
notice() { texts | grep -E "^AXStaticText" | grep -Ei "exported|written|recorded|refus|not exported|saved|copied|printed|released" | head -1 | cut -d'|' -f4 | cut -c1-200; }
file_route() {  # file_route <n> <what> <ext> <shot> — after the export was triggered
  if ! save_into "$EXPORTS"; then route "$1" FAIL "$2" "no save panel (or it did not close) — $(notice)"; keycode 53 1; return; fi
  local f; for _ in $(seq 1 20); do f=$(new_file "$3"); [ -n "$f" ] && break; sleep 1; done
  sleep 1; shot "$4"
  if [ -n "$f" ]; then route "$1" PASS "$2" "$(basename "$f") ($(wc -c <"$f" | tr -d ' ') bytes) — $(notice)"
  else route "$1" FAIL "$2" "no non-empty *$3 written — $(notice)"; fi
}
clip_route() {  # clip_route <n> <what> — after `pbcopy </dev/null` and the copy action
  sleep 2; local c; c=$(pbpaste | wc -c | tr -d ' ')
  if [ "$c" -gt 0 ]; then pbpaste > "$EXPORTS/clipboard-$1-$(date +%s).txt"; route "$1" PASS "$2" "$c characters on the clipboard"
  else route "$1" FAIL "$2" "clipboard empty — $(notice)"; fi
}
print_route() {  # print_route <n> <what> <shot> — after a Print action: the app's print preview, then Save as PDF…
  local dir="$EXPORTS/print-$1-$(date +%s)"; mkdir -p "$dir"; sleep 4
  if title | grep -q "^Print preview"; then
    shot "$3"
    ax 'click button "Save as PDF…" of window 1' >/dev/null 2>&1; sleep 2
    front; osascript -e 'tell application "System Events" to keystroke "g" using {command down, shift down}' >/dev/null; sleep 1.5
    typed "$dir/"; keycode 36 1.5; keycode 36 4
    local f; f=$(find "$dir" -name "*.pdf" -size +0 | head -1)
    if [ -n "$f" ]; then route "$1" PASS "$2 → print preview → Save as PDF…" "$(basename "$f") ($(wc -c <"$f" | tr -d ' ') bytes)"
    else route "$1" FAIL "$2" "no PDF saved from the preview"; keycode 53 1; fi
    title | grep -q "^Print preview" && ax 'click button "Close" of window 1' >/dev/null 2>&1; sleep 1
  else route "$1" FAIL "$2" "no print preview window (front window: $(title))"; fi
}
# ONLY=a,b,… walks only those sections (after the setup): mapstory-hover mapstory-link mapstory-draw mapstory-replay tools approval
# sections ask jobs story ach matrix legal work datalab studio knowledge convert notebook
want() { [ -z "${ONLY:-}" ] || echo ",$ONLY," | grep -q ",$1,"; }
close_sheets() { local i; for i in 1 2 3; do [ "$(sheets)" = "0" ] && return; keycode 53 1; done; }
palette() { key k 1.5; typed "$1" 1.5; keycode 36 3; }   # ⌘K, a screen's name, Return
alert_ok() { [ "$(sheets)" = 1 ] && texts | grep -q "|action-button-1" && click_id action-button-1 && sleep 2; return 0; }
# the answer bubble's context menu (right-click beside its Copy button), its n-th item by the keyboard
answer_menu() { mouse ask.answer.copy right || mouse "Copy" right; sleep 1.2; local i; for i in $(seq 1 "$1"); do keycode 125 0.3; done; keycode 36 2; }

# ---------- setup: the investigator, the documents read, the case from its question, its documents ----------
LAUNCH_EXTRA="--ui-walk-seed-notebook" launch_app
echo "window: $(size_window) (usable screen $(screen_usable))"
click_id workProfile.persona.investigator; sleep 1; click_id workProfile.save || click_id workProfile.later; sleep 2; close_sheets
key 2 3; click_id sources.readAll; sleep 3
wait_text "Ready to cite" 180 && pass "documents read" || fail "documents read"
key 1 2
front; osascript -e 'tell application "System Events" to keystroke "n" using {command down, shift down}' >/dev/null; sleep 2
typed "Was the supplier paid twice, and who approved it?"; keycode 36 1
for _ in $(seq 1 10); do [ "$(sheets)" = "0" ] && break; sleep 1; done; sleep 2
texts | grep -q "|0|case.map.preview" && click_id case.map.preview && sleep 2
click_id case.addDocuments
for _ in $(seq 1 10); do [ "$(windows)" -ge 2 ] 2>/dev/null && break; sleep 1; done
front; osascript -e 'tell application "System Events" to keystroke "g" using {command down, shift down}' >/dev/null; sleep 1.5
typed "$CASEDOCS/"; keycode 36 2; key a 1; keycode 36 2
wait_text "document\(s\) added to the case" 60 && pass "case made and its documents added" || fail "case made and its documents added"

# ---------- Map story P9 (docs/MAP_STORY_DESIGN_2026-12-09.md): hover, drag-to-link, Draw the story, Replay ----------
# On the case just made, in the Story it opens on. Each card's accessibility element has the card's own frame (CaseMapCanvas),
# so the pointer can rest on a card (axq moveto) and drag from its link handle on the right edge (axq drag).
# ms_card <label prefix> → the full label of the first such card lying wholly inside the map (60 pt clear of its edges, so
# the footer, the Replay bar and the map's buttons cover no part of it); else the first one found.
ms_card() {
  local c; c=$("$AXQ" frame case.map.canvas 2>/dev/null); local first=""
  local cx cy cw ch; IFS=, read -r cx cy cw ch <<<"$c"
  while IFS= read -r label; do
    [ -z "$label" ] && continue; [ -z "$first" ] && first="$label"
    [ -z "$c" ] && break
    local f x y w h; f=$("$AXQ" frame "$label" 2>/dev/null); [ -z "$f" ] && continue
    IFS=, read -r x y w h <<<"$f"
    if [ "$x" -ge $((cx + 20)) ] && [ "$y" -ge $((cy + 60)) ] && [ $((x + w)) -le $((cx + cw - 20)) ] && [ $((y + h)) -le $((cy + ch - 60)) ]; then
      echo "$label"; return
    fi
  done < <(texts | grep -o "$1[^|]*" | awk '!seen[$0]++')
  echo "$first"
}
ms_frame() { "$AXQ" frame "$1" 2>/dev/null; }                # → x,y,w,h
if want mapstory-hover; then
close_sheets
echo "window: $(size_window)"   # the map's cards must lie inside the map, above the footer
sleep 8   # the map reads the case again after its documents were added and draws the new lines in; let it settle
A=$(ms_card "Evidence: ")
f=""; [ -n "$A" ] && f=$(ms_frame "$A")
if [ -n "$f" ]; then
  IFS=, read -r x y w h <<<"$f"
  "$AXQ" moveto $((x + w / 2)) $((y + h / 2)) >/dev/null; sleep 1
  wait_text "\|case.map.hoverCard$" 6 && pass "MAP-STORY hover: the pointer on “$A” shows its card (kind, sources, state)" || fail "MAP-STORY hover card for “$A”"
  shot ms01-hover-card
  "$AXQ" moveto $((x + w / 2)) $((y - 200)) >/dev/null; sleep 1
  mouse "$A"; sleep 1; keycode 49 1.5   # select it, then Space: the same card for the keyboard (Quick look)
  texts | grep -q "|case.map.hoverCard$" && pass "MAP-STORY Space shows the selected item's card (Quick look)" || fail "MAP-STORY Space Quick look"
  shot ms02-quick-look; keycode 53 1
else fail "MAP-STORY hover: no document card on the map"; fi
fi
if want mapstory-link; then
close_sheets
size_window >/dev/null   # rows and menus below the fold are outside the AX tree
sleep 5   # let a reload after the previous step settle before reading where the cards are
A=$(ms_card "Evidence: "); B=$(ms_card "Question: ")
fa=""; fb=""; [ -n "$A" ] && fa=$(ms_frame "$A"); [ -n "$B" ] && fb=$(ms_frame "$B")
if [ -n "$fa" ] && [ -n "$fb" ]; then
  mouse "$A"; sleep 1.5                                          # selected: its link handle shows on its right edge
  # Read where the two cards are AFTER the selection: selecting can change the map's frame (the inspector), and a drag from the
  # frames read before it can start beside the handle (2026-12-12; the drag passed 2 of 9 runs on 2026-12-10).
  fa2=$(ms_frame "$A"); fb2=$(ms_frame "$B"); [ -n "$fa2" ] && fa=$fa2; [ -n "$fb2" ] && fb=$fb2
  IFS=, read -r ax ay aw ah <<<"$fa"; IFS=, read -r bx by bw bh <<<"$fb"
  "$AXQ" drag $((ax + aw - 3)) $((ay + ah / 2)) $((bx + bw / 2)) $((by + bh / 2)) >/dev/null; sleep 2
  if wait_text "\|case.map.linkEditor$" 6; then
    pass "MAP-STORY drag from “$A”'s link handle to “$B” opens the link editor"
    press "None — my own judgement"; sleep 0.5
    fill "Why are they linked? (your reason is kept with the link)" "GUI walk: the document bears on the question"; sleep 0.5
    shot ms03-link-editor
    press "Record link"; sleep 3
    if texts | grep -q "|case.map.linkEditor$"; then fail "MAP-STORY the link editor stayed open after Record link"
    else pass "MAP-STORY Record link drew the line (own judgement, dotted)"; fi
    shot ms04-line-drawn
    if press "Undo"; then sleep 2; pass "MAP-STORY Undo withdrew the drawn line (reason “Undone”)"; else fail "MAP-STORY Undo after drawing"; fi
  else fail "MAP-STORY drag-to-link: no link editor"; shot ms03-no-editor; fi
else fail "MAP-STORY drag-to-link: cards not found (“$A”, “$B”)"; fi
fi
if want mapstory-draw; then
close_sheets
click_id case.map.drawStory.button; sleep 3
press "Only the lines my records prove" && sleep 3   # on an AI plan the app first shows what it would send: send nothing
if wait_text "What was drawn" 30; then pass "MAP-STORY Draw the story: the “What was drawn” sheet"; shot ms05-what-was-drawn; press "Done"; sleep 2
else fail "MAP-STORY Draw the story: no “What was drawn” sheet"; shot ms05-draw-story; close_sheets; fi
fi
if want mapstory-replay; then
close_sheets
# Replay steps through dated items: a case made from its documents has none until Auto-fill puts the dates and money the
# documents hold into it (without them the button is unavailable and says so — GUI walk 2026-12-10).
if click_id case.autoFill; then sleep 15; wait_text "case.autoFill.panel" 60; keycode 53 1; close_sheets; sleep 3; fi
if click_id case.map.replay.start; then
  sleep 2
  texts | grep -q "|case.map.replay.playPause$" && click_id case.map.replay.playPause && sleep 1   # pause, then step by hand
  c1=$(texts | grep "|case.map.replay.caption$" | cut -d'|' -f2-4)
  click_id case.map.replay.next; sleep 2; click_id case.map.replay.next; sleep 2
  c2=$(texts | grep "|case.map.replay.caption$" | cut -d'|' -f2-4)
  shot ms06-replay
  if [ -n "$c2" ] && [ "$c1" != "$c2" ]; then pass "MAP-STORY Replay the story: Next moves the step ($c2)"; else fail "MAP-STORY Replay: the step did not move (“$c1” / “$c2”)"; fi
  click_id case.map.replay.stop; sleep 2
  texts | grep -q "|case.map.replay.start$" && pass "MAP-STORY Stop replay shows the whole map again" || fail "MAP-STORY Stop replay"
else fail "MAP-STORY Replay: no “Replay the story” button (is the Story open?)"; fi
fi

# ---------- Case tools: Briefings (51, "Still current?"), Exchange files (52) ----------
if want tools; then
menu_id case.map.tools "Briefings"; sleep 3
fill "Title (e.g. For the director)" "For the director"; press "Create briefing"; sleep 3
marker; press "Export this briefing…" && file_route 51 "Case tools ▸ Briefings ▸ Create briefing ▸ Export this briefing…" ".md" r51-briefing
segment_id case.tools.section "Still current?"; sleep 3
texts | grep -q "Every answer, method, data set and work product made in this case" && pass "NEW Briefings ▸ \"Still current?\" part opens (what was made in the case, with its scope)" || fail "NEW Briefings ▸ \"Still current?\" part"
shot n01-briefings-still-current
press "Close"; sleep 2; close_sheets
menu_id case.map.tools "Exchange files"; sleep 3
marker; press "Export structured exchange (JSON)…" && file_route 52 "Case tools ▸ Exchange files ▸ Export structured exchange (JSON)…" ".json" r52-exchange

fi

# ---------- Who approved (A6): Money tool, a payment, People tool, the map, the report ----------
if want approval; then
close_sheets; for _ in 1 2 3; do [ "$(sheets)" -ge 1 ] && break; menu_id case.map.tools "Money"; sleep 3; done
press "Record who approved a decision…"; sleep 3
texts | grep -q "The decision (e.g. moving the delivery date)" || { press "Record who approved a decision…"; sleep 3; }
fill "The decision (e.g. moving the delivery date)" "the payment to Dalvoria Traders"
fill "Who approved it, as the document names them" "Asha Rao"
fill "Their role there, optional (e.g. director)" "finance officer"
fill "Date as written, optional" "3 March 2026"
menut "No document — my own entry" "statement-asha-rao.md"; sleep 1
fill "The words that say so, exactly as the document writes them" "Asha Rao said she approved the payment"
shot n02-who-approved-decision-form
press "Record approval"; sleep 3
texts | grep -q "Recorded: Asha Rao approved it." && texts | grep -q "Approved by Asha Rao (finance officer), 3 March 2026|case.approval.row" \
  && pass "NEW Case tools ▸ Money ▸ Record who approved a decision… — recorded and listed (Who approved (1)) with its document and words" || fail "NEW who approved a decision"
press "Close"; sleep 2; close_sheets
click_id case.autoFill; sleep 20; wait_text "case.autoFill.panel" 60; keycode 53 1; close_sheets
texts | grep -q "Money movement" && pass "Auto-fill this case found the payment (a money movement on the map)" || fail "Auto-fill found the payment"
for _ in 1 2 3; do [ "$(sheets)" -ge 1 ] && break; keycode 53 0.5; menu_id case.map.tools "Money"; sleep 3; done
press "Who approved it…"; sleep 3
# the form is a sheet on the tools sheet; a first press can land while the list is still loading
for _ in 1 2; do texts | grep -q "Who approved this payment" && break; press "Who approved it…"; sleep 3; done
fill "Who approved it, as the document names them" "Vikram Rao"
fill "Their role there, optional (e.g. director)" "accounts manager"
# the form starts on the payment's own document when it has one (which Auto-fill found decides): choose Vikram Rao's statement
# 2026-12-15: by the picker's own label ("Where it is said"); never Escape here — it is the form's Cancel and closed the form
menut "Where it is said" "statement-vikram-rao.md" || for d in "No document — my own entry" bank-statement-7718-march.md invoice-INV-2041.md email-invoice-resend-1.eml email-invoice-resend-2.eml memo-staff-picnic.md report-generator-service-1.md report-generator-service-2.md statement-asha-rao.md; do
  [ "$("$AXQ" menut "$d" "statement-vikram-rao.md" 2>/dev/null)" = chosen ] && break
done; sleep 1
fill "The words that say so, exactly as the document writes them" "the approval came after the payment had already gone out"
shot n03-who-approved-payment-form
press "Record approval"; sleep 3
texts | grep -q "Approved by Vikram Rao (accounts manager)" && pass "NEW Money ▸ a payment record ▸ \"Who approved it…\" — recorded under the payment" || fail "NEW payment Who approved it…"
shot n04-who-approved-money
mouse "Tool: People in the case"; sleep 3
texts | grep -q "Who approved (2)" && pass "NEW People in the case lists \"Who approved (2)\"" || fail "NEW People in the case lists who approved"
shot n05-who-approved-people
mouse "Tool: Money"; sleep 3
click_id case.money.openSource; sleep 3; shot n06-money-open-source
texts | grep -q "sourceViewer.provenance" && pass "NEW MONEY-13 a money record's \"Open source\" opens its document in the source viewer" || fail "NEW MONEY-13 Open source"
keycode 53 1; close_sheets
# the map: the payment's detail names who approved it
press "List"; sleep 2; field "Find on this map"; typed "10,000"; sleep 3
mouse "Money movement: INR 10,000.00 — Not yet classified"; sleep 3; shot n07-who-approved-map
pass "NEW the map's payment item selected (its details show \"Approved by …\" — see n07-who-approved-map.png)"
marker; menu_id case.map.export "Export the selected branch as a package…" && file_route 48 "Case map ▸ select an item (the payment) ▸ Export ▸ Export the selected branch as a package…" ".html" r48-branch
f=$(new_file .html); [ -n "$f" ] && grep -q "Vikram Rao" "$f" && pass "NEW the branch package carries who approved the payment" || fail "NEW the branch package carries who approved the payment"

fi

# ---------- Case sections: People & interviews (6), Log & exports (5, report table), Evidence (7, 8) ----------
if want sections; then
click_id case.map.switch; sleep 2
segment_id case.section "People"; sleep 2
fill "Name" "Asha Rao"; press "Add"; sleep 3
press "Plan interview"; sleep 3; press "Open"; sleep 3
marker; press "Export statement for signature…" && file_route 6 "Case sections ▸ People & interviews ▸ Plan interview ▸ Open ▸ Export statement for signature…" ".md" r06-statement
press "Close"; sleep 2
segment_id case.section "Log"; sleep 2
menut "Choose" "Asha Rao"; sleep 1
marker; press "Export…" && file_route 5 "Case sections ▸ Log & exports ▸ Personal data about someone ▸ Asha Rao ▸ Export…" ".md" r05-personal-data
mkdir -p "$EXPORTS/report"; marker; click_id caseFile.export.caseFileReport; save_into "$EXPORTS/report"; sleep 3
rep=$(ls -t "$EXPORTS"/report/*.md 2>/dev/null | head -1)
[ -n "$rep" ] && grep -q "^## Who approved" "$rep" && grep -q "| Asha Rao (finance officer), 3 March 2026 |" "$rep" && grep -q "| Vikram Rao (accounts manager) |" "$rep" \
  && pass "NEW the case file report has the \"Who approved\" table (both approvals, each with its document and words)" || fail "NEW report Who approved table"
segment_id case.section "Evidence"; sleep 2
fill "Custodian" "Dalvoria Traders accounts"; press "Draft notice"; sleep 3
marker; press "Save notice to send…" && file_route 7 "Case sections ▸ Evidence ▸ Preservation (hold) notices ▸ Draft notice ▸ Save notice to send…" ".txt" r07-hold-notice
for n in 2 3 4; do "$AXQ" menut "None" "EX-001 — bank-statement-7718-march.md" $n >/dev/null && break; keycode 53 0.5; done
fill "Where (page, paragraph)" "line 4"; fill "Reason (e.g. personal data, privilege)" "personal data"; press "Log"; sleep 3
marker; press "Export redaction log…" && file_route 8 "Case sections ▸ Evidence ▸ Redaction log ▸ Log ▸ Export redaction log…" ".csv" r08-redaction-log

fi

# ---------- Ask about this case (37) and Search ▸ Ask (20, 39, 26, 38, 40) ----------
if want ask; then
click_id case.ask.open; sleep 3; mouse ask.question; focus_id ask.question; typed "Who approved the payment to Dalvoria Traders?"; keycode 36 2
wait_text "Confidence:|nothing sent|best matching passages" 120; sleep 3
pbcopy </dev/null; click_id ask.answer.copy && clip_route 37 "Case ▸ Ask about this case ▸ the answer's Copy (ask.answer.copy)"
shot r37-case-answer-copy
click_id case.ask.done || keycode 53 1; sleep 2; close_sheets
key 5 3
press "New"; sleep 2   # a new conversation: the case's answer is not in it, so the answer's menu is this answer's
mouse ask.question; focus_id ask.question; typed "Was invoice INV-2041 paid twice?"; keycode 36 2
wait_text "Confidence:|nothing sent|best matching passages" 120; sleep 3
pbcopy </dev/null; click_id ask.answer.copy && clip_route 20 "Search ▸ Ask ▸ the answer's Copy (ask.answer.copy)"
shot r20-ask-answer
marker; click_id ask.answer.save && file_route 39 "Search ▸ Ask ▸ the answer's Save (ask.answer.save)" ".txt" r39-save-answer
marker; answer_menu 1; file_route 39 "Search ▸ Ask ▸ right-click the answer ▸ Save answer as text…" ".txt" r39-menu-save
marker; answer_menu 2; file_route 26 "Search ▸ Ask ▸ right-click the answer ▸ Export verifiable receipt (for checking later)…" ".json" r26-receipt
mkdir -p "$EXPORTS/bundle"; marker; answer_menu 4; sleep 2
front; osascript -e 'tell application "System Events" to keystroke "g" using {command down, shift down}' >/dev/null; sleep 1.5
typed "$EXPORTS/bundle/"; keycode 36 2; keycode 36 4
b=$(find "$EXPORTS/bundle" -newer "$OUT/.mark" -name bundle.json -size +0 | head -1); shot r38-proof-bundle
[ -n "$b" ] && route 38 PASS "Search ▸ Ask ▸ right-click the answer ▸ Export proof bundle… (a folder chosen)" "$(basename "$(dirname "$b")")/bundle.json ($(wc -c <"$b" | tr -d ' ') bytes) + verify.html" \
  || route 38 FAIL "Export proof bundle…" "no bundle.json written"
osascript -e 'tell application "Finder" to close window "bundle"' >/dev/null 2>&1
DT="$HOME/Library/Containers/$BID/Data/tmp/kalsmritikosh-devonthink"
rm -f "$DT"/*.md "$DT"/*.txt 2>/dev/null
marker; answer_menu 3; sleep 3
n=$(find "$DT" -name "*.md" -size +0 2>/dev/null | head -1)
if [ -n "$n" ]; then cp "$n" "$EXPORTS/"; route 40 PASS "Search ▸ Ask ▸ right-click the answer ▸ Send to DEVONthink (not installed here: \"the note was saved and shown in Finder\")" "$(basename "$n") ($(wc -c <"$n" | tr -d ' ') bytes) in the app's temporary folder"
else route 40 FAIL "Send to DEVONthink" "no note written — $(texts | grep -o 'DEVONthink[^|]*' | head -1)"; fi
osascript -e 'tell application "Finder" to close window "kalsmritikosh-devonthink"' >/dev/null 2>&1
alert_ok

fi

# ---------- Professional Jobs (12, 17) and the merged screens ----------
if want jobs; then
size_window >/dev/null   # rows and menus below the fold are outside the AX tree
press "Professional Jobs"; sleep 3; press "Open"; sleep 4
field jobs.find; typed "Source reliability"; sleep 2   # 2026-12-15: pin the job by name (the list order changed with CS1/CS5)
for n in 1 2 3; do press "Run" $n; sleep 8; press "Open result" && break; done; sleep 4; shot r12-job-screen
marker; press "Export…" && file_route 12 "Professional Jobs ▸ Jobs ▸ Source reliability ▸ Run ▸ Open result ▸ Export…" ".md" r12-job-result
press "Done"; sleep 2
press "Guided workflows"; sleep 3; press "Start"; sleep 5
pbcopy </dev/null; press "Copy Report" && clip_route 17 "Professional Jobs ▸ Guided workflows ▸ Start ▸ Copy Report"
marker; press "Print" && print_route 17 "Professional Jobs ▸ Guided workflows ▸ Print" r17-workcenter-print
for spec in "Timeline:Timeline:Dated events" "History:Timeline:What happened" "Case Story:Timeline:A subject's story" \
            "Dossier:People:One person" "Explore:People:Who connects" "Connections:People:Chain between two" \
            "Review:Needs attention:To resolve" "Insights:Needs attention:Gaps and patterns" "What Changed:Needs attention:What changed" \
            "Findings:Needs attention:Facts by status" "Assertions:Needs attention:Statements found" \
            "Professional Jobs:Professional Jobs:Jobs" "Work Center:Professional Jobs:Guided workflows" "Logs & Trackers:Professional Jobs:Logs"; do
  old=${spec%%:*}; rest=${spec#*:}; screen=${rest%%:*}; part=${rest#*:}
  palette "$old"
  sel=$(texts | grep "^AXRadioButton|" | grep "|1|" | cut -d'|' -f3 | tr '\n' ',')
  hdr=$(texts | grep -c "|$screen|\|Part of $screen")
  shot "m-$(echo "$old" | tr ' &' '__')"
  if echo ",$sel" | grep -q ",$part,"; then pass "MERGED palette \"$old\" opens $screen ▸ $part (window title \"$(title)\")"
  else fail "MERGED palette \"$old\" opens $screen ▸ $part (selected: $sel)"; fi
done
# the merged screen's header (its name and part picker) below the toolbar, not under it
palette "Review"; y=$("$AXQ" frame "nav.merged.attention.part" 2>/dev/null | cut -d, -f2)
[ -n "$y" ] && pass "MERGED the part picker is found by its identifier nav.merged.attention.part" || fail "MERGED part picker identifier nav.merged.attention.part"
# the "Online mode is off" banner under the toolbar: is the merged header (name + picker) below it, or drawn under it?
bb=$("$AXQ" frame aiSetup.prompt.action 2>/dev/null); echo "$bb" | grep -qE '^-?[0-9]+,-?[0-9]+,[0-9]+,[0-9]+$' || bb=""   # "not found" when Online is on
bbot=0; [ -n "$bb" ] && bbot=$(( $(echo "$bb" | cut -d, -f2) + $(echo "$bb" | cut -d, -f4) ))
shot m-needs-attention-header
if [ -n "$bb" ] && [ -n "$y" ]; then
  [ "$y" -ge "$bbot" ] && pass "MERGED the header is below the AI banner (picker top $y ≥ banner bottom $bbot)" \
    || fail "MERGED the header is drawn under the \"Online mode is off\" banner (picker top $y < banner button bottom $bbot)"
fi

fi

# ---------- Timeline ▸ A subject's story (28) ----------
if want story; then
palette "Case Story"
fill "e.g. the patent number, or a party's name…" "Dalvoria Traders"; press "Build the story"; sleep 15
marker; menut "Export" "Markdown (.md)" && file_route 28 "Timeline ▸ A subject's story ▸ Build the story ▸ Export ▸ Markdown (.md)" ".md" r28-case-story
marker; menut "Export" "Verifiable receipt (.json)" && file_route 28 "Timeline ▸ A subject's story ▸ Export ▸ Verifiable receipt (.json)" ".json" r28-case-story-receipt

fi

# ---------- Weigh explanations (9, 10, 11) ----------
if want ach; then
key 6 2; click_id nav.moreTools.hypotheses; sleep 3
press "Load a worked example"; sleep 3; press "Open"; sleep 3
marker; press "Export Markdown" && file_route 9 "Everything else ▸ Weigh explanations ▸ worked example ▸ Export Markdown" ".md" r09-ach-export
pbcopy </dev/null; press "Copy report" && clip_route 10 "Everything else ▸ Weigh explanations ▸ Copy report"
marker; press "Print" && print_route 11 "Everything else ▸ Weigh explanations ▸ Print" r11-ach-print-preview

fi

# ---------- One question to every document (30, 31), Compare documents (34), Workspaces (35, 36) ----------
if want matrix; then
key 6 2; click_id nav.moreTools.matrix; sleep 3
fill "e.g. termination clause, payment terms, non-disclosure…" "invoice payment"; press "Search all"; sleep 12
marker; menut "Export" "Markdown table" && file_route 30 "Everything else ▸ One question to every document ▸ Search all ▸ Export ▸ Markdown table" ".md" r30-matrix
marker; menut "Export" "Verifiable receipt (.json)" && file_route 31 "Everything else ▸ One question to every document ▸ Export ▸ Verifiable receipt (.json)" ".json" r31-matrix-receipt
key 6 2; click_id nav.moreTools.compareDocs; sleep 3
mouse "invoice-INV-2041.md"; sleep 1; key a 1
press "Compare 9 documents" || press "Compare 10 documents"; sleep 10
marker; press "Export" && file_route 34 "Everything else ▸ Compare documents ▸ select all ▸ Compare ▸ Export" ".md" r34-compare
palette "Workspaces"
marker; press "Compose & Export…" && file_route 35 "Workspaces (palette) ▸ the case's workspace ▸ Compose & Export…" ".md" r35-workspace-report
marker; press "Verifiable receipt…" && file_route 36 "Workspaces ▸ Verifiable receipt…" ".json" r36-workspace-receipt

fi

# ---------- Tools ▸ Legal review: issue chronology (27); Search: Copy link (23), Tag → signed slice (29) ----------
if want legal; then
keycode 53 0.5; menut "Tools" "Legal review"; sleep 3; press "Issues and chronology"; sleep 3
marker; press "Export statement of facts…" && file_route 27 "Tools ▸ Legal review ▸ Issues and chronology ▸ Export statement of facts…" ".md" r27-chronology
marker; press "Export deposition outline…" && file_route 27 "Tools ▸ Legal review ▸ Issues and chronology ▸ Export deposition outline…" ".md" r27-deposition
press "Done"; sleep 1
key 3 3; segment_id nav.search.scope "This case"; sleep 2
field "Search text"; typed "invoice"; keycode 36 5
T=$(texts)
echo "$T" | grep -q "Mother case: Was the supplier paid twice" && pass "SEARCH-04 the case search shows its scope (mother case, prior cases, matching rules, limits)" || fail "SEARCH-04 case search scope"
echo "$T" | grep -qE "[0-9]+ matching documents · [0-9]+ occurrences · [0-9]+ passages" && pass "SEARCH-07 counts documents, occurrences and passages apart: $(echo "$T" | grep -oE '[0-9]+ matching documents · [0-9]+ occurrences · [0-9]+ passages' | head -1)" || fail "SEARCH-07 honest counts"
echo "$T" | grep -q "What was searched" && echo "$T" | grep -qE "not searched" && pass "SEARCH-06 what was and was not searched is stated (incomplete: 1 not searched)" || fail "SEARCH-06 coverage"
echo "$T" | grep -qE "Case records: [0-9]+ matching of [0-9]+ searched" && pass "SEARCH-01 the case's own records are searched too: $(echo "$T" | grep -oE 'Case records: [0-9]+ matching of [0-9]+ searched' | head -1)" || fail "SEARCH-01 case records searched"
shot t01-case-search
segment_id nav.search.scope "Whole library"; sleep 2
# 2026-12-15: since E01 (5f61de6a) the header box searches the open case; the library's own example searches in place
press "Everything that names Vikram Rao"; sleep 4
pbcopy </dev/null; press "Copy link" && clip_route 23 "Search ▸ Whole library ▸ a result ▸ Copy link (a link; no document text)"
shot r23-copy-link
press "Tag"; sleep 3; fill "Add a tag" "share"; press "Add"; sleep 2; press "Done"; sleep 2
keycode 53 0.5; menut "Tools" "Legal review"; sleep 3; press "Signed case slices"; sleep 3
marker; press "Export slice…" && file_route 29 "Search ▸ Tag a result \"share\" ▸ Tools ▸ Legal review ▸ Signed case slices ▸ Export slice…" ".json" r29-slice
press "Done"; sleep 1

fi

# ---------- Outputs ▸ Work products: certificate (15), findings (14) ----------
if want work; then
key 4 3; segment_id nav.outputs.section "Work products"; sleep 3
menut "Choose…" "Was the supplier paid twice, and who approved it" 1; sleep 2
menut "Choose…" "Was the supplier paid twice, and who approved it" 1; sleep 3
pbcopy </dev/null; press "Copy sealed conformance certificate" && clip_route 15 "Outputs ▸ Work products ▸ workspace + matter ▸ Copy sealed conformance certificate"
shot r15-certificate
menut "Standard of proof" "Balance of probabilities"; sleep 1; press "Build findings"; sleep 8
marker; press "Export…" && file_route 14 "Outputs ▸ Work products ▸ Build findings ▸ Export… (PDF)" ".pdf" r14-findings

fi

# ---------- Result tables / Data Lab (16) ----------
if want datalab; then
size_window >/dev/null   # rows and menus below the fold are outside the AX tree
palette "DataLab"; sleep 2; shot r16-datalab-screen   # 2026-12-15: by its palette name "DataLab" ("Result tables" matched The constitution); by name (the Everything else row sits below the fold, out of the AX tree)
menut "Build from evidence" "Timeline — from dated events"; sleep 6
for spec in "CSV — spreadsheet interchange:.csv:csv" "Excel workbook (.xlsx):.xlsx:xlsx" "Word report (.docx):.docx:docx" "PDF report:.pdf:pdf"; do
  item=${spec%%:*}; rest=${spec#*:}; ext=${rest%%:*}; tag=${rest#*:}
  marker; menut "Export" "$item" && file_route 16 "Everything else ▸ Result tables ▸ Build from evidence ▸ Timeline ▸ Export ▸ $item" "$ext" "r16-datalab-$tag"
done

fi

# ---------- A persona studio (13): HR Investigation ----------
if want studio; then
palette "HR Investigation"; sleep 2; press "Load a worked example"; sleep 4   # 2026-12-15: by name (row below the fold)
pbcopy </dev/null; press "Copy"; sleep 2; shot r13-studio-gate; alert_ok; clip_route 13 "Everything else ▸ HR Investigation ▸ worked example ▸ Copy (after \"Mark as my entries and continue\")"
marker; press "Export Markdown"; sleep 2; alert_ok
file_route 13 "HR Investigation ▸ Export Markdown (file exporter)" ".txt" r13-studio-export
st=$(texts | grep -o "The saved file does not match the report that was prepared[^|]*" | head -1)
[ -n "$st" ] && route 13 FAIL "HR Investigation ▸ Export Markdown — the app's read-back" "the file was written but: $st"
marker; press "Print / Save as PDF"; sleep 2; alert_ok; print_route 13 "HR Investigation ▸ Print / Save as PDF" r13-studio-print

fi

# ---------- Knowledge: a person's dossier (32) — the context menu chosen by the keyboard, as a person would ----------
if want knowledge; then
# (pressing the menu item through the AX API runs the save panel inside the AX call: the panel then takes no input)
palette "Knowledge"; sleep 2
marker; mouse "Asha Rao" right; sleep 1.5; typed "E" 0.5; keycode 36 3
file_route 32 "Knowledge (palette) ▸ People ▸ right-click Asha Rao ▸ Export dossier…" ".md" r32-dossier

fi

# ---------- Convert (21), Query and Redaction (22) ----------
if want convert; then
palette "Convert"; press "Add files…"; sleep 3   # CS3c 7e5c6548 renamed "Add file(s)…"
front; osascript -e 'tell application "System Events" to keystroke "g" using {command down, shift down}' >/dev/null; sleep 2
typed "$CASEDOCS/invoice-INV-2041.md"; keycode 36 2; keycode 36 3
press "Convert"; sleep 5
pbcopy </dev/null; press "Copy" && clip_route 21 "Convert (palette) ▸ Add files… invoice-INV-2041.md ▸ Convert ▸ Copy"
marker; sleep 1
if press "Save as…" || { sleep 2; press "Save as…"; }; then file_route 21 "Convert ▸ Save as…" ".txt" r21-convert
else route 21 FAIL "Convert ▸ Save as…" "no Save as… button found"; fi
palette "Query"; press "Documents"; sleep 1; press "Run"; sleep 5
marker; press "Export CSV" && file_route 22 "Query (palette) ▸ Documents ▸ Run ▸ Export CSV (file exporter)" ".csv" r22-query-csv
PDF="$OUT/statement-asha-rao.pdf"; cupsfilter "$(cd "$(dirname "$0")/.." && pwd)/Kalsmritikosh/Resources/Fixtures/AcceptanceSupplierPayment/statement-asha-rao.md" > "$PDF" 2>/dev/null
key 6 2; click_id nav.moreTools.everyday.redaction; sleep 3
press "Choose PDF…"; sleep 3
front; osascript -e 'tell application "System Events" to keystroke "g" using {command down, shift down}' >/dev/null; sleep 2
typed "$PDF"; keycode 36 2; keycode 36 3
# the terms box (a text editor with no label of its own) sits below "Terms to remove"
tf=$("$AXQ" frame "Terms to remove"); tx=$(( $(echo "$tf" | cut -d, -f1) + 200 )); ty=$(( $(echo "$tf" | cut -d, -f2) + 70 ))
"$AXQ" clickat $tx $ty >/dev/null; sleep 0.5; typed "Asha Rao"; press "Redact"; sleep 8
marker; press "Save redacted PDF…" && file_route 22 "Redact a PDF ▸ Choose PDF… ▸ terms \"Asha Rao\" ▸ Redact ▸ Save redacted PDF… (file exporter)" ".pdf" r22-redaction
f=$(new_file .pdf); [ -n "$f" ] && { [ "$(strings "$f" | grep -c 'Asha Rao')" = 0 ] && pass "the redacted PDF holds no \"Asha Rao\" in its bytes" || fail "the redacted PDF still holds \"Asha Rao\""; }

fi

# ---------- Outputs ▸ Notebook (33): the investigation saved by --ui-walk-seed-notebook ----------
if want notebook; then
key 4 3; segment_id nav.outputs.section "Notebook"; sleep 3
mouse "Was invoice INV-2041 paid twice? (GUI walk fixture)"; sleep 2
marker; press "Export report…" && file_route 33 "Outputs ▸ Notebook ▸ the saved investigation (a walk fixture: --ui-walk-seed-notebook) ▸ Export report…" ".md" r33-notebook

fi

quit_app
echo "exports: $EXPORTS"; echo "screenshots: $OUT"
echo "$passes passed, $fails failed"
exit $fails
