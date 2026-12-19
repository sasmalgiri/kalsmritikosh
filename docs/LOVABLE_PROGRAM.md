# The "love it" programme — Investigations Made Easy (owner decision 2026-12-06)

Owner, 2026-12-06: "I am not in a hurry to publish it. I want to make it loved by you … I will publish it after it
complies with all of your conditions to love it."

The agent's verdict on candidate 992afe17 was "passable — yes; love — not yet". This file turns "love" into conditions
that can be checked. Publishing waits until every condition is met or the owner waives one in writing. No new features
outside this programme.

Facts behind it: two read-only audits of 2026-12-06 (first 15 minutes and core flow; the case report), the legal/privacy
review of 2026-12-05 (`release/approvals/legal-privacy.md`), FAIR12-LIVE (`docs/evidence/agent-eval-2026-11-23/`).

## The conditions

| # | Condition | How it is checked |
|---|---|---|
| L1 | **The first 15 minutes work.** A new investigator sees value before paying: introduction → sample case or own documents → first cited answer → report, with no dead end, no unexplained word, and the plan sheet only when they first add their own documents. | A UI test walks the path on the real app; a recorded GUI walk with screenshots; every label on the path read for jargon. |
| L2 | **Simple by default.** One "Start a case" entry; inside a case the five core steps — add documents, ask, timeline, money, report — are visible first; every other tool is one click away under "More", not removed. AI is turned on from one sheet reachable from Ask. | Surface counts (case tools shown, sidebar rows) asserted in tests; the AI sheet path tested. |
| L3 | **The report is the hero.** A report a professional can sign and send as it stands: cover (title, case number, client, date, version, draft/approved), summary of findings, scope and methodology (sources reviewed, AI involvement), findings with exhibits and quotes, chronology and money as real tables, conflicting evidence, limitations, investigator's declaration with signature block; header and "Page N of M" on every page; A4 or Letter; preview before saving. | Read-back tests of the PDF and Word files (sections, page count, header/footer on each page, tables); a rendered page inspected. |
| L4 | **Trust on real-shaped data.** No confident-wrong answer on a fresh held-out set; ≥ 98 % correct; the known checker and money items fixed (harbor uncurrencied split, page re-send loop, E21 two-date drops). | A fresh live fair run (budget needs the owner's approval) scored blind; unit tests for each fix. |
| L5 | **Real investigators have used it.** 3–5 investigators use a TestFlight build on their own cases; every wrong answer and every point where they got stuck is recorded and fixed or answered. | The owner recruits; the agent prepares the pilot kit (guide, in-app "this answer is wrong" report kept on the Mac and exportable by the person, a short questionnaire) and works the findings. |
| L6 | **No known privacy or money defect.** Every open legal/privacy item closed (LS33 transcription, LN21 batch retention, LN29 privilege on re-read); relay money edge cases closed. | The legal/privacy record reads APPROVED; relay tests. |
| L7 | **It holds up at size.** A 5,000-document case imports and answers within stated times on a base Mac, without hangs. | A measured run recorded in `docs/evidence/`. |
| L9 | **Recordings are transcribed well on the Mac, without Google.** Interviews, voicemails and recorded calls become timecoded text on this Mac (nothing sent); the investigator names the speakers. Google transcription on the AI plans is not offered until its key is set (owner 2026-12-06: skip for now). If Apple's current recogniser is not good enough on real recordings, move to Apple's newer on-device engine (macOS 26) before considering Google. | A measured run on real-shaped recordings (interview, phone call, noisy room): word accuracy and time per minute recorded in `docs/evidence/`; the app's texts promise only what runs. |
| L8 | **It feels finished.** Accessibility (VoiceOver labels, keyboard), every empty state names one next step, plain language everywhere, one product name, consistent persona counts. | GUI walk checklist; the existing help/jargon tests extended. |

## Order of work

1. L1 + L2 first-run fixes (paywall after value, one start button, AI sheet from Ask, case tools filtered, ask inside the case, one timeline).
2. L3 the report.
3. L6 open items (transcription decision, LN29, page re-send).
4. L4 checker and money items, then the live fair run (owner budget).
5. L8 polish pass, L7 scale run.
6. L5 pilot (owner recruits), then fix what the pilot finds.
7. Re-freeze, full CI, legal/privacy confirmation, owner decides to publish.

## Status

Audited 2026-12-12 against `investigations-next` (after CS1–CS6 and the commits f4e43ec3 … 4320c9e1). Marks: **DONE** —
the condition's check passes agent-side; **PARTLY** — some of it is done, the rest is listed; **OWNER-ONLY** — what is left
needs the owner (a person, a budget, a Mac, counsel). No condition is marked met because a build passes.

| # | Status | What is done (evidence) | What is left |
|---|---|---|---|
| L1 | **PARTLY** | No whole-window paywall; the introduction says what really happens; one "Start an investigation" → New case…; a real Settings ▸ Online; one product name (2df149c2). Opening a case is now free: a new person starts a case without a plan and the plan sheet, with its reason, opens the first time they add their own documents; the sample case never asks (f050df1f, `LovableProgramTests.plansOnFirstOwnDocuments`). GUI walk with screenshots 2026-12-08 (6aa46d0f, b57f2311, 93569e99) and the scripted UI walk `bash scripts/gui-walk.sh` (044d6a20, 16 of 16 checks) | No walk of the path has been run since CS1–CS6 changed the screens (languages, persona slices, workspace layout): re-run `scripts/gui-walk.sh` and a recorded walk; XCTest's KalsmritikoshUITests still need macOS Automation Mode (the owner's password once) |
| L2 | **DONE** (by tests) | Everyday case tools first, the rest under More tools (d625c280); Found in the documents first (7a7f24b3); money from the documents (3fc266b9); ask inside the case (43d84a66); Track B merges 2026-12-09. Surface counts pinned (`LovableProgramTests.l2SurfaceCounts`: case tools 6 + 9 listed for every profession, sidebar 4 + 3 + 2, Home 5 buttons, Evidence 4 tabs, Everything else 19 + 14, case 7 tabs); one AI sheet from Ask (`l2OneAISheet`, source-level) | The AI sheet click-through is part of the L1 walk |
| L3 | **PARTLY** | Summary of findings, conflicting evidence, declaration + signature block, internal file as Appendix A, PDF/Word header and Page N of M, A4/Letter (250b32b7); case reference and preparer, "How this report was prepared", real Word tables and aligned PDF columns, preview before saving (8cee9646, 3df23ca4). Now (f4e43ec3): the cover names the client as the case records it ("Client not recorded" otherwise), the version (the issued-output revision from the CS5 issuance records; "draft (not issued)" otherwise) and Draft / Approved (Approved only under the case's approval of exactly this revision); "How this report was prepared" states whether AI read the documents, under which plan or provider kind (from the recorded runs, never a model name), what the evidence check verified, or that the case was prepared without AI; the chronology is a Date \| What happened \| Source table. The report body is written in the export language when issued (baa8a0c4) | No recorded client field exists: the client comes from the issue dialog's client recipient, a "Client" reference or the lawyer's/genealogist's intake; a rendered page of the new cover not yet inspected; a professional has not signed one (L5) |
| L4 | **PARTLY** | The three known items fixed: 33bf5d8e (harbor uncurrencied split — money by party), b3ea1ec6 (claim check E21 two-date drops), 00eac5b8 (page re-send loop). Measured offline on the FAIR12-LIVE recorded replies: 101 → 103 of 106 correct (**97.2 % — below the 98 % condition**), 3 answers changed, none worse, still 1 confident-wrong (a reader verdict) (FAIR12-LIVE.md, L4_CHECKER_FIXES.md). (The commits cited here earlier — 2020d549, a4b8d60c, 7a77b6a6 — are not in this branch; the three above are the ones that landed.) Now (2026-12-12, fe58f642): every remaining checker/money item closed or found already closed — E21 date stripping and bound words (b3ea1ec6), "seven-and-a-half" (75babd5f), the Ask check line on reopen (fbe6794c), "£1,042220" and the barclays q1 money line (fe58f642, `L4MoneyLineTests`). Same recorded replies re-run at the branch: **103/106 (97.2 %) before and after**; the three misses are reader conclusions (hard-vantage q2 CW, glencore q7 P, visa q7 P), so 98 % is not reachable offline without changing the replies or the key (L4_CHECKER_FIXES.md, 2026-12-12) | **OWNER-ONLY:** the fresh blind live fair run (budget ≈ US$40, owner's approval); the picture re-read per page-reading pass on Highest Precision — **decided 2026-12-12: the owner accepts that cost**. Also 2026-12-12: Highest Precision adds a text-only reading (the documents' own text, without page readings) beside the second reading (TextOnlyReadingTests) |
| L5 | agent side **DONE**; rest **OWNER-ONLY** | "This answer is wrong…" under every answer, kept beside it in the encrypted ledger, never sent, exported by the person as CSV; docs/PILOT_KIT.md (guide, reporting, questionnaire) (7170d652, `LovableProgramTests.answerWrongReports`) | **OWNER-ONLY:** recruit 3–5 investigators for a TestFlight pilot; then the agent fixes what they report |
| L6 | **PARTLY** | LN29 done (7a7f24b3: a privileged mark carries to later versions); LS33 closed agent-side 2026-12-07 (recordings transcribed on the Mac only; terms 1.15, privacy policy 7 December 2026) Relay money edge cases closed 2026-12-12 (bb2657de, d6a03591; not deployed): non-Latin requests reserved for Anthropic's exact token count (byte ceiling if it cannot be counted), packs follow the person (a lapsed plan's packs usable; pay-as-you-go packs after a plan's allowance; terms 1.16), the allowance taken in one transaction under contention — relay 57/57 | **Waived 2026-12-12:** LN21 accepted without counsel (owner). Agent side: a fresh legal/privacy review of the current build (CS1–CS6 added languages, country packs and issued outputs) so `release/approvals/legal-privacy.md` can read APPROVED |
| L7 | **PARTLY** | Measured (defef70a): 5,000 documents into one case in 7 min 35 s (91 ms each), a question in 1.9 s, peak 516 MiB, no hangs — on a 10-core 16 GB Mac (docs/evidence/SCALE_5000.md) | Re-measure on the current schema (CS2–CS5 migrations since); **OWNER-ONLY:** the base (8 GB) Mac run |
| L8 | **PARTLY** | Code audit 2026-12-07 and off-screen pass 2026-12-08 (VoiceOver labels, keyboard, empty states, plain words, one product name, nine professions, text size); the two owner wording items (2d7fa870); two VoiceOver gaps from the automatic walk fixed (docs/evidence/L8_POLISH.md, `LovableProgramTests l8*`). Now: the ⌃⌘T help line is derived from the real case-tool list and translated, so it cannot drift (868bb9dd, `CaseMapAccessibilityTests.toolsLineFollowsTheToolList`); module names, feature groups and the Tools menu are translated (4320c9e1) | The live VoiceOver / Full Keyboard Access / largest-text check by a person; native-speaker review of the ten machine-drafted languages (all `needs_review`) |
| L9 | **PARTLY** | Measured and improved (99bd5d90, 0b63a856): four voices, the newer on-device recogniser first on macOS 26 — mean word error 31.4 % → 22.4 %, an 8 m 47 s recording in 6 s (docs/evidence/TRANSCRIPTION_L9.md) | Phone-call and noisy-room recordings not measured; names are still the weak point; real recordings from the pilot (L5) are the real test |

## Owner decisions 2026-12-12 (in writing, relayed to the agent)

- **Accuracy bar confirmed: 98 %** (L4) — unchanged; the last offline measurement is 97.2 % (103 of 106), below it. Re-measured 2026-12-12 after the last checker/money fixes: still 103 of 106 — the three misses are reader conclusions.
- **Owner checking waived: the app releases without owner checking.** Waived: the L5 pilot (3–5 investigators), the native /
  practitioner review of the ten machine-drafted languages and of the procedure packs (L8, CS4), the live VoiceOver / keyboard /
  largest-text check by a person (L8), the base 8 GB Mac run (L7) and the fresh live blind fair run (L4, ≈ US$40).
- **Disclosed honestly all the same:** the ten translations are unreviewed machine drafts (`needs_review` in every catalogue,
  and said so in Settings ▸ Legal & Privacy and on the translated terms pages — the English text governs); the procedure packs
  are not practitioner-checked (as the packs and the case header say); no pilot has used the app.
- **No counsel** (L6): the app ships without a lawyer's review; LN21 is accepted as is (`release/approvals/legal-privacy.md`).
- **Publisher:** Shrabani Sasmal. **Highest Precision:** the page-picture re-read cost is accepted; a text-only reading is
  added beside the second reading (L4 row).
- **Agency edition:** later, not part of this release.

**Verdict (2026-12-12):** under the owner's waivers the owner-only parts of L4, L5, L6, L7 and L8 no longer hold publishing back.
Still open agent-side, not waived: the L1 walk re-run after CS1–CS6, the L7 re-measure on the current schema, and the 98 % bar
(L4) — 97.2 % on the recorded replies; whether to publish below it is the owner's call. L3 and L9 keep their listed items.
