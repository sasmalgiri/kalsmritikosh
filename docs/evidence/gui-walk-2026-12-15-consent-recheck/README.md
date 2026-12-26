# Consent walk re-check (agent, 2026-12-15 14:43–15:05 IST)

`docs/evidence/gui-walk-2026-12-15/walk-consent.sh` with `SKIP_PLANS=1`, throwaway ledger (`--ui-test --acceptance-case`),
simulated AI Included plan, nothing sent or bought.

| Build | Result |
|---|---|
| Debug of 5964fbd6 (8a6fda26: only the innermost open host presents the permission sheets) | **7 of 8 — FAIL "Not now result"**: the walk's wait matched for a moment, but no "Let the AI read this case?" sheet was on screen when it was read (`on-5964fbd6-c03-texts.txt` has none), and the case question ended as an evidence-only reading with "the AI reader did not answer (Walk simulation — nothing sent)" instead of "You have not allowed the AI to read this case's documents" (`on-5964fbd6-no-sheet-answer.png`). The 5964fbd6 candidate is withdrawn for this |
| Debug of the fix (every open nested host presents, as walked 8/8 on 9844803d; only the innermost host, or the root with none open, may decline when its copy is dismissed) | **8 passed, 0 failed** (`walk-on-fix-output.txt`, consent-sheet.png, consent-not-now.png, consent-allowed.png) |

Nothing was sent in either run (the walk simulation stops every send).
