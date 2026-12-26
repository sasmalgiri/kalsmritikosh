#!/bin/bash
# The first-launch agreement walked on screen (owner 2026-12-24): the app on the throwaway ledger with the agreement
# asked (--ui-show-agreement; the other walks skip it). Checks: the screen and its six points are shown before the app;
# both links are there; Agree and continue is disabled until the box is ticked; ticking enables it; agreeing shows the app.
# (Kept on later launches and asked again on a new terms version: AgreementGateTests — a --ui-test launch starts with
# cleared preferences, so a relaunch here would always ask.)
#
# Usage: APP=/path/to/Kalsmritikosh.app OUT=<dir> bash scripts/gui-walk-agreement.sh
set -u
. "$(cd "$(dirname "$0")" && pwd)/gui-walk/lib.sh"
[ -n "$APP" ] && [ -d "$APP" ] || { echo "FAIL no Debug build found"; exit 2; }
LAUNCH_EXTRA="--ui-show-agreement" launch_app
t=$(texts)
echo "$t" | grep -q "Before you start"; check $? "the agreement is shown before the app"
n=$(echo "$t" | grep -c "not legal, financial, medical\|can be incomplete or wrong, even when\|for the personal data of other people\|AI is used only if you turn it on\|a qualified person must review it first\|You must be 18 or older")
[ "$n" -ge 6 ]; check $? "its six points are shown ($n)"
echo "$t" | grep -q "Read the Terms of Use" && echo "$t" | grep -q "Read the Privacy Policy"; check $? "both links are shown"
echo "$t" | grep -q "Investigations Made Easy can't\|New case"; [ $? != 0 ]; check $? "the app itself is not shown yet"
echo "$t" | grep -q "agreement.checkbox" && echo "$t" | grep -q "agreement.agree" && echo "$t" | grep -q "agreement.quit"
check $? "each control has its own identifier"
shot agreement-1-shown
# Agree before the box is ticked does nothing (the button is disabled): the agreement stays.
press agreement.agree; sleep 2
texts | grep -q "Before you start"; check $? "Agree and continue does nothing before the box is ticked"
press agreement.checkbox; sleep 1
texts | grep "agreement.checkbox" | grep -q "|1|"; check $? "the box is ticked"
shot agreement-2-ticked
press agreement.agree; sleep 4
t=$(texts)
echo "$t" | grep -q "Before you start"; [ $? != 0 ]; check $? "after agreeing, the agreement is gone and the app is shown"
shot agreement-3-agreed
quit_app
echo "$passes passed, $fails failed"
[ "$fails" = 0 ]
