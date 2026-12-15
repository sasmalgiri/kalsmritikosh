# GUI walks on the consent fix 9844803d — 2026-12-15 (AGENT)

Walked by the agent (Claude), not a person. Build: Debug made by Xcode from the working tree at 9844803d (6985bbe0 + the
release records and CI of d07780bb / 44110af3 / d89cd613 + the fix). Every launch: `scripts/gui-walk/lib.sh` `launch_app`
(`--ui-test --acceptance-case --ui-walk-simulated-plan=aiIncluded`): throwaway ledger, nothing sent or bought. Only the walked
copy was quit, by its own PID. Text files are stripped of the account's home path; screenshots are window-only and show no
account name.

| File | What |
|---|---|
| `consent-walk-output.txt`, `consent-sheet.png`, `consent-not-now.png`, `consent-allowed.png`, `c03/c04/c05-*-texts.txt` | `docs/evidence/gui-walk-2026-12-15/walk-consent.sh` unchanged (`SKIP_PLANS=1`): **8 passed, 0 failed** — the permission sheet over the Ask panel, Not now, asked again, Allow stopped by the walk simulation |
| `routes-rewalk-output.txt`, `routes-rewalk.tsv` | `scripts/gui-walk-routes.sh` after this commit's script updates, full run: 69 passed, 10 failed |
| `routes-rewalk-subset-output.txt` | `ONLY=tools,approval,jobs,datalab` after the last script update (picker choice): the who-approved chain passes; the run stops at a `found` variable only set in a section ONLY left out (walk-script limit of ONLY, not the app) |
| `r12-job-screen.png` | route 12: "1 of 11 jobs match “Source reliability”" — the job card is below the fold of the 556 pt-tall window, so its Run button is not in the accessibility tree |
| `ms01-hover-card.png` | MAP-STORY hover: the map gets the window's lower third; no document card lies wholly inside it, so the walk rests the pointer on one under the footer |
