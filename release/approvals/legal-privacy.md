# Gate `legal-privacy` — owner acceptance (no counsel) on top of the AGENT review record

Decision: ACCEPTED
By: Owner (publisher) — decisions of 2026-12-12 (no counsel) and 2026-12-24 ("i accept now do it", "no more live testing we are going for release with this … aggrement click", "do it" for the website), given in writing to the agent and recorded in `SHIP_DECISIONS.md`; this file was written by the agent (Claude) from those decisions, not signed by the owner in it
Role: owner
Date: 2026-12-24
Commit: 82c40e33b5412fa6f5efe89f0d273a090e3e96d1

Re-pointed by the agent (Claude), 2026-12-24, to 82c40e33, which replaces 2dd810d8. What changed, as it bears on privacy and the legal texts: **an express agreement before use** on the Mac and the iPhone/iPad (the key points, links to the Terms and the Privacy Policy, "I have read and agree …", recorded with its version and time on the device, asked again on a new version); **Terms of Use 1.17** (agreement, no professional relationship, measured accuracy, "not fully checked", acceptable use incl. never the only basis for a decision about a person and no practice the law prohibits, liability the law keeps); **Privacy Policy of 24 December** (AI text labelled, no automated decision, the agreement record stays on the device); no on-device AI anywhere in the copy; the own-key meter counts at the answering model's prices and counts refused replies; e-mail attachments named in the text sent with an allowed case; a conclusion whose only gap is a figure is shown labelled "not fully checked". The website (landing, privacy, terms + ten translations, support) is published from `main` (07178367 and the Support fix after it) and matches the app. No counsel review (waived 2026-12-12); the agent's note in SHIP_DECISIONS stands: no text removes liability the law keeps.

## Record on 2dd810d8 (previous candidate, kept)

Earlier decision: ACCEPTED
Earlier by: Owner (publisher) — decision of 2026-12-12, given in writing to the agent and recorded in `SHIP_DECISIONS.md`; this file was written by the agent (Claude) from that decision, not signed by the owner in it
Earlier role: owner
Earlier date: 2026-12-12
Earlier commit: 2dd810d8ada23f1d7713ea63cbf19892f03d3fb3

Re-pointed by the agent (Claude), 2026-12-19, to 2dd810d8, which replaces 67bf9f87. What changed, as it bears on privacy:
scanned and transcribed text reaches the AI case reading only after a person approves it (fewer pages can be sent, never
more); Read with AI keeps its reply as drafts of the original's pages and no longer imports a separate document; the AI
rescue sends only the chosen pages; Send to DEVONthink and Import a DEVONthink database are not offered; the Astra
(OpenAI Responses) adapter exists only with a mock transport behind a switch that is constant off in release builds — no
HTTP transport, the network helper's allow-list and the disclosures unchanged; the new transcription tables are covered by
case erasure and person erasure; the app follows the system appearance; the 3D map in the app's colours; country date,
number and money conventions (on-device). No change to the relay, the permission sheets' wording, encryption or the
privacy copy.

Re-pointed by the agent (Claude), 2026-12-18, to 67bf9f87, which replaces 71139602. What changed, as it bears on privacy:
the adaptive high-detail 3D path (owner 2026-12-17/18; off by default) draws the same authorised records with bundled studio
models — no network API; the mesh loader reads only its own bundled files and logs only a mesh file check failure (no case
data); a record's model is chosen only from typed facts the host already shows. The phone's request sheet names empty
fields, its request list says when it could not be read, New case says what is still needed; the 3D compass and record menu
moved. No change to what is sent, to whom, the permission sheets, the relay, the privacy copy, encryption or erasure.

Re-pointed by the agent (Claude), 2026-12-18, to 71139602, which replaces 6245396c. What changed, as it bears on privacy: the
3D map's record menu, carrying, full screen and the phone's long-press menu (owner 2026-12-17) — on-device only, no network
API, no logging in the 3D code (SpatialRecoveryTests.noNetworkNoLogging); a note or dispute about a map record is an ordinary
case note in the ledger (its reference names the record), erased and exported like every case note; the phone's case screens
now keep their own navigation stack and the touched 3D surface answers the tap. No change to what is sent, to whom, the
permission sheets, the relay, the privacy copy, encryption or erasure. The note below for 6245396c applies unchanged.

Re-pointed by the agent (Claude), 2026-12-17, to 6245396c (= 8d53f136 plus two test files), which replaces b58b8755. What changed since, as it bears on
privacy: (1) the 3D Orbit map (owner 2026-12-15) draws the case's already-authorised records on this device's GPU — no
network API and no logging in the shipped 3D code (SpatialRecoveryTests.noNetworkNoLogging), camera state never written
to the ledger, only IDs and labels on the GPU; (2) the "may contradict this answer" search of an answer made in a case now
reads only that case's authorised documents (it could quote another case's documents — a privacy improvement); (3) money
records Auto-fill added stay out of the figures until a person accepts them; (4) a DEBUG-only launch option for live
evaluations (`--ui-walk-own-key-from-env`, compiled out of Release — `#if DEBUG`, gate no-debug-boot-args-in-release);
(5) wording fixes. No change to what is sent, to whom, the permission sheets, their wording, the relay, the privacy
copy, the encryption or the erasure. The note below for b58b8755 applies unchanged.

Re-pointed by the agent (Claude), 2026-12-15, to b58b8755, which replaces 5964fbd6 (withdrawn the same day): it adds only
the consent fix in `Kalsmritikosh/UI/ConsentSheets.swift` (which copy of the AI permission sheet is shown and which may
decline on dismiss — the permissions, their wording and what they allow are unchanged), its test and walk evidence. The
note below for 5964fbd6 applies unchanged.

Earlier re-point (5964fbd6):
Re-pointed by the agent (Claude), 2026-12-15, from 6985bbe0 to the new combined candidate 5964fbd6, on the owner's
standing 2026-12-12 decision (it is not tied to a commit's code). What changed between the two, checked with
`git diff --stat 6985bbe0 5964fbd6`: the Mac app's UI only — which sheets host the AI permission sheets (the permissions
themselves, their wording and what they allow are unchanged; an action started inside a sheet now shows its permission
instead of waiting forever), two sheets start their AI work after closing, one Search sentence (with ten machine-draft
translations); tests; CI files; walk scripts; records. No terms, privacy policy, support page, listing, entitlement,
`PrivacyInfo.xcprivacy`, network path, relay or iOS code changed. The provenance and limits below still apply unchanged
(no agent confirmation review covers 992afe17..6985bbe0, nor 6985bbe0..5964fbd6, which adds no legal or privacy
surface).

Previous candidate 6985bbe0 (combined macOS + iOS, frozen 2026-12-14; superseded by 5964fbd6, `docs/RELEASE_CANDIDATE.md`). The owner accepted shipping
without counsel: LN21 (Message Batches retention wording) accepted as published, no lawyer's review of the terms,
privacy policy, label or listing. LN29 closed by 7a7f24b3 (2026-12-06). LS33 closed agent-side 2026-12-07. No open item
of the agent review below remains on the agent side.

Provenance and limits, stated plainly:
- `release/approvals/README.md` says human-gate records are written by the responsible person. This one was written by
  the agent from the owner's relayed 2026-12-12 decision, on instruction to record it for candidate 6985bbe0. The owner
  may replace it with his own record at any time; the release check parses the fields and does not authenticate a person.
- The agent's legal/privacy review below covers 0fb6a57b..992afe17. **No agent confirmation review covers
  992afe17..6985bbe0** (306 commits: the iPhone/iPad standalone cases with camera, microphone and on-device recognition,
  case packages and disclosure history, 11 interface languages with machine-translated terms, the phone's privacy and
  support copy, the 2fc51349 restriction of health and sensitive papers). The owner's acceptance is the decision of
  record; the earlier review's sentence "re-point this record after a confirmation review" was not carried out.
- Still the owner's, before upload: publish the privacy and support pages; confirm the iOS App Privacy answer "Data Not
  Collected"; the encryption questionnaire (L-5, including case packages) for the iOS and Mac apps.

## Agent review record for 992afe17 (history, kept)

Agent decision at the time: APPROVED WITH ITEMS
Reviewer: AGENT (Claude) — agent review per owner decision 2026-11-01, as AGENT legal/privacy reviewer
Reviewed on: 2026-12-05
Reviewed commit: 992afe17cab83edc0bc9a60126615e3afc6e5c19

This is an agent review, not a lawyer's opinion. It is a read-only review of the code and documents (git and file reads); the reviewer did not build, run tests, use the GUI or contact the live relay.

Summary: confirmation review of 0fb6a57b..992afe17 — the 381 commits up to 86d3c600 plus the fix commits 0024686d, e914d961, d46c67d0 and 992afe17. No blocker remains.
- Network: the helper allows POST to `api.anthropic.com` and `kals-ai-relay.kalsmritikosh-ai-relay.workers.dev`; GET to those two hosts for batch status and results only; a timestamp POST of at most 256 bytes; the five public-record hosts; captures from the host the person named. All are listed in DATA_FLOW §1, THREAT_MODEL T4 and the review notes. No entitlement or `PrivacyInfo.xcprivacy` changed.
- AI permissions: once per case (background work never asks and stops when the permission is withdrawn or lapses); once per question outside a case; once per import, in memory, covering that import's own work only.
- Erasure: a case erasure cancels the case's background AI work and waits up to 30 s; `ai_page_readings`, `answer_checks` and `case_ai_records` rows go with the case.
- Relay: stores no content; `batch_holds` and `status_cache` are disclosed.
- Texts: terms 1.14; `privacy.html` dated 5 December 2026; the App Privacy label is still accurate; no placeholders in the public pages or the listing.
- Names: a keyword check of the UI strings found no real person or firm.

Items found and fixed during this review (2026-12-05):
- LS29 (blocker) — the case map assistant sent open allegations, task titles and evidence requests without a preview. Fixed in 0024686d: the case text is shown word for word before "Send and run" (`CaseAIAssistService.outsideDocumentsPreview`; test `SmartMapS10Tests.outsideDocumentsPreviewed`); LN25: it is re-read at send time (e914d961).
- LS35 (blocker) — an import's "Use AI" was kept across launches and covered later background upkeep on any document. Fixed in e914d961: in memory, that import's task tree only.
- LS37 (blocker) — the post-import checks (pinned questions over the whole archive) ran inside an allowed import. Fixed in d46c67d0 (`ImportAIPermission.outsideImport`).
- LS38 (blocker) — the import queue reused the first import's choice for later imports. Fixed in 992afe17: each queued file keeps its own import's choice (test `UnifiedPathRound2Tests.queuedFilesKeepTheirChoice`).
- LS30, LS31, LS32, LS34, LS36, LN18, LN19, LN20, LN22, LN23, LN24, LN26, LN27, LN28 — fixed (DATA_FLOW v12, THREAT_MODEL v6, `privacy.html`, listing, relay README, the import sheet).

Open items (conditions of this approval):
- LS33 (owner, before upload): the relay has no `GEMINI_API_KEY`, yet the terms, privacy policy and listing offer transcription on AI plans. Set the key, or say that transcription is not offered yet. **Closed agent-side 2026-12-07** after the owner's decision (recordings are transcribed on the Mac only; no key): the app no longer offers online transcription even if the relay reports it (`AIIncludedRelay.onlineTranscriptionReleased = false`; the route stays in code); terms 1.15 and `privacy.html` dated 7 December 2026, the listing, the privacy label notes, DATA_FLOW v13, help, the plans' terms, the AI setup sheet and the in-app privacy text say recordings are transcribed on the Mac with Apple's on-device speech recognition and not sent (test `TranscriptionOnThisMacTests`). Owner: publish the changed terms and privacy pages; the label still declares Audio Data conservatively — dropping it is the owner's choice.
- LN21 (counsel): how long Anthropic keeps Message Batches results was not verified against the "within 30 days" wording. **Accepted by the owner 2026-12-12: the app ships without counsel** (decision relayed to the agent; `SHIP_DECISIONS.md`); the wording stays as published.
- LN29 (note, not traced to a send): a folder re-read under "Use AI" may re-ingest a changed file whose earlier version was marked privileged; the import route has no privilege check. **Closed — fixed in 7a7f24b3 (2026-12-06):** a privilege mark carries across the versions of one document (`SensitiveScopeRepository`; test in `LovableProgramTests`).
- The new tests and LS25's `CaseErasureTests` case must pass in CI.

Earlier items: LS26 fixed in code (tests not checked); LS27 fixed (fields of a real sandbox JWS not checked); LS28 became LS29, fixed; LN13, LN14 fixed; LS25 CI not checked. Carried over: LN15, LN16, LN17, LN4, LN6, LN8, LN9, LN10, LN11, LN12, and the owner steps LS6 and LS10.

If the uploaded commit is not 992afe17, re-point this record after a confirmation review.

Status 2026-12-12 (owner decisions, recorded by the agent): no item of this record is open on the agent side — LS33 closed
2026-12-07, LN29 closed by 7a7f24b3, LN21 accepted by the owner without counsel. Also 2026-12-12: publisher Shrabani Sasmal
everywhere in display text; the terms and in-app notices in ten languages as machine translations, the English text governing
(the accepted text remains terms 1.15, 7 December 2026). At the time the fields at the top were the agent's record for
992afe17; the release gate (`scripts/release_check.py`) needs `Decision: APPROVED` (or ACCEPTED) and the frozen candidate's
full commit. On 2026-12-14 the fields at the top were set to the owner's 2026-12-12 acceptance for candidate 6985bbe0, written
by the agent from that decision (see the provenance note at the top).

Review: [docs/agent-reviews/candidate-review-992afe17-legal-privacy.md](../../docs/agent-reviews/candidate-review-992afe17-legal-privacy.md). Earlier record: [docs/agent-reviews/candidate-review-0fb6a57b-legal-privacy.md](../../docs/agent-reviews/candidate-review-0fb6a57b-legal-privacy.md).

