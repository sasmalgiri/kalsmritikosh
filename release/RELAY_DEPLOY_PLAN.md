# Relay deploy plan — packs follow the person, non-Latin sizing, allowance under contention

Prepared 2026-12-13. **Deployed 2026-12-13** (owner approved "do as per your recommendation" + "continue"): version `83f45627-24e5-4076-897e-938f7ebe83ae` from the relay source of CI-green commit `970528c2` (unchanged at HEAD); rollback target `35fda726`. Before deploy: `npm test` 58/58. After deploy: `/v1/sellable` → `{"sellable":true,"transcription":false}`; unauthenticated `/v1/messages` → 402. Sandbox-plan checks (step 4) and the next-day cron check (step 5) are still to do.

## What is deployed now

| | |
|---|---|
| Worker | `kals-ai-relay` at `https://kals-ai-relay.kalsmritikosh-ai-relay.workers.dev` |
| Last deploy | 2026-12-07, Cloudflare version `35fda726` |
| Source of that deploy | `relay/` as of commit `3027ad40` (status and sellable carry `transcription`) |
| Changes since | `a11c3594` changed only `relay/README.md`. `bb2657de` is the only change to the relay's code. |

## What changes (commit `bb2657de`, relay side of the app commit `d6a03591`)

1. **Non-Latin text sizing.** A request with 200 or more non-ASCII characters is reserved for Anthropic's own count of that exact request.
   - The count comes from `POST /v1/messages/count_tokens`. It is free and generates no reply. It uses the existing `ANTHROPIC_API_KEY`.
   - The reservation is never below the old estimate.
   - If the count fails, the request is reserved for a byte ceiling instead: one token per UTF-8 byte at most.
   - Size limits (`too-large`) still use the old weighted estimate. The actual charge is still the provider's `usage`.
   - English and other mostly-ASCII requests are unchanged and are never sent to the count endpoint.
2. **Packs follow the person.**
   - A pack bought with an AI plan can still be spent after the plan lapses. The person presents the pack's own signed transaction as the pay-as-you-go credential. This spends that plan's packs only, never its allowance.
   - A plan request may carry a pay-as-you-go pack's signed transaction in the new optional header `x-kals-pack-transaction`. That pack must be verified to Apple's root, in the same environment, on record and unrefunded. Those packs are then spent after the plan's allowance and the plan's own packs.
   - A missing, unknown, refunded or forged header links nothing. The request is then served from the plan alone, exactly as before.
3. **Allowance under contention.** What is left of the month's allowance is now taken in one D1 batch (a single SQL transaction). This replaces a ten-try compare-and-swap that could charge bought packs while allowance was left.

No new secret, no new `[vars]` entry, no change to `wrangler.toml`, and no new route.

## Compatibility with app builds already in users' hands

Apps released before `d6a03591` never send `x-kals-pack-transaction`, and never present a plan's pack as a pay-as-you-go credential.

**Evidence:**

- **New test.** `relay/test/relay.test.ts`, "compatibility (app builds before d6a03591) …". It sends the previous app's request shape: the plan's signed transaction only. It checks that:
  1. the request is accepted (200) and charged from the allowance;
  2. once the allowance is used up, the plan's own pack pays, exactly as before;
  3. the person's pay-as-you-go pack on its own token account is **not** counted or spent without the header;
  4. with the plan's packs empty, the answer is `credits-used` (402) and nothing is sent;
  5. the old pay-as-you-go request (the pack's own credential on its own account) is unchanged: packs only;
  6. an English request is never sent to the count endpoint;
  7. the receipt (`kals`) has exactly the same fields the deployed relay returns: `allowanceLeft, allowanceUsed, caseReadCredits, charged, dailyLimit, dailyUsed, fallback, model_requested, model_served, monthlyCredits, perRequestCredits, periodEndsAt, periodStartsAt, plan, reserved, topUps`.
- **The same test passes on the deployed source.** It was run unchanged against `relay/` extracted from `3027ad40` (`node --test --test-name-pattern=compatibility`: 1/1 pass) and against the current source (1/1 pass). The old request shape behaves the same on both relays.
- **Full suite.** `cd relay && npm test`: **58/58 pass.** This includes `test/d1-store.test.ts`, which runs the production `D1Store` (including its `json_each` queries) on real SQLite with `schema.sql`.

**The one behaviour an old app can notice.** This is intended, not a regression:

- A request with 200 or more non-ASCII characters (Hindi, Chinese, Japanese, Arabic and so on) is now reserved higher, at Anthropic's count instead of the weighted guess.
- Near a limit, an old app can therefore get `too-costly` (413), `credits-used` (402) or `daily-limit` sooner than before. The old app already handles all three codes and shows their messages.
- The amount **charged** is unchanged: it is the actual usage, rounded up to whole credits.
- The higher reservation exists so that the publisher is never charged more by the provider than the relay reserved.

**Order of releases.** An app build that includes `d6a03591` relies on this relay:

- Against the old relay, its header is ignored, so the plan alone pays. That is harmless.
- Against the old relay, a lapsed plan's pack sent as a pay-as-you-go credential is refused with `no-pack-account` (402).

So **deploy the relay before, or together with, the first app build that contains `d6a03591`.**

## D1 schema

**No migration is needed.**

- `relay/schema.sql` last changed in `4a9d8ff0` (2026-11-30, the Highest Precision plan). The database was created and deployed after that (2026-12-04), so the live `kals-relay` database already has every table and column.
- `bb2657de` adds no table, column or index. It reads the existing `topups` and `allowance` tables. `json_each` is part of SQLite's JSON functions, which D1 provides.
- Do **not** run `npm run db:init` against the live database. It is for first-time setup only.

The live database can be checked without changing it:

```
cd relay
npx wrangler d1 execute kals-relay --remote --command "SELECT name FROM sqlite_master WHERE type='table' ORDER BY name"
# expected: allowance, batch_holds, daily, spend, status_cache, topups (plus _cf_KV / d1_migrations if Cloudflare lists them)
npx wrangler d1 execute kals-relay --remote --command "SELECT value FROM json_each('[\"a\",\"b\"]')"
# expected: two rows
```

## Deploy

From a clean checkout of the commit to be released:

```
cd relay
npm test                     # 58/58 must pass
npx wrangler deployments list   # note the current version id (35fda726) for rollback
npm run deploy               # = wrangler deploy
```

`wrangler` needs network access, and the owner's Cloudflare login (`npx wrangler login` if asked). Secrets are already set and are not touched by a deploy.

**Rollback:** `npx wrangler rollback <previous version id>`. No data migration is involved, so a rollback is safe at any time.

## Post-deploy check

1. `curl -s -X POST https://kals-ai-relay.kalsmritikosh-ai-relay.workers.dev/v1/sellable`
   - Expect JSON with `"sellable": true` (while the month's spend is under the cap) and `"transcription": false`.
2. A question with no subscription credential:
   `curl -s -o /dev/null -w "%{http_code}\n" -X POST https://kals-ai-relay.kalsmritikosh-ai-relay.workers.dev/v1/messages -d '{"messages":[{"role":"user","content":"hi"}]}'`
   - Expect `402`. Nothing is forwarded.
3. `npx wrangler deployments list` shows the new version as current.
4. With a Sandbox (TestFlight) AI plan on a test Mac:
   - Ask one English question. Expect an answer and a receipt that lowers the allowance.
   - Ask one question with a long Hindi passage. Expect an answer. The reservation may be higher, but the charge is close to the English rate per token.
   - If a pay-as-you-go Sandbox pack exists on the same Apple account: use up the Sandbox day's allowance, then ask again. With an app build containing `d6a03591`, the pack is spent. With an older build, the answer is `credits-used`, as before.
5. The next day, check that the daily cron job ran: `npx wrangler d1 execute kals-relay --remote --command "SELECT COUNT(*) FROM batch_holds"` should show no stale holds older than an hour.
