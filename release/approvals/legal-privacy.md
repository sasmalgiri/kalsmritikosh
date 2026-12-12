# Gate `legal-privacy` — AGENT review record (not counsel)

Decision: APPROVED WITH ITEMS
By: AGENT (Claude) — agent review per owner decision 2026-11-01
Role: AGENT legal/privacy reviewer
Date: 2026-12-05
Commit: 992afe17cab83edc0bc9a60126615e3afc6e5c19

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
(the accepted text remains terms 1.15, 7 December 2026). The fields at the top stay the agent's record for 992afe17: the
release gate (`scripts/release_check.py`) needs `Decision: APPROVED` (or ACCEPTED) and the frozen candidate's full commit — the
owner writes those for the candidate he uploads; the agent does not sign on the owner's behalf.

Review: [docs/agent-reviews/candidate-review-992afe17-legal-privacy.md](../../docs/agent-reviews/candidate-review-992afe17-legal-privacy.md). Earlier record: [docs/agent-reviews/candidate-review-0fb6a57b-legal-privacy.md](../../docs/agent-reviews/candidate-review-0fb6a57b-legal-privacy.md).
