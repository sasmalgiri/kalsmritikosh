# AI relay (AI Included, AI Pro and pay as you go)

The small server behind the **AI Included** and **AI Pro** subscriptions and the **pay-as-you-go credit packs** of
Investigations Made Easy. It
holds the publisher's Anthropic and Gemini keys (never the app), confirms each subscriber's plan with
Apple, meters every request in **credits** (1 credit = US$0.01 of real provider cost) and enforces a
global monthly safety cap. It stores **counts and credits only** — never a question, a passage or an
answer.

## Plans and credits (owner decisions 2026-11-04; the one place: `src/policy.ts`)
| Plan | Credits / month | One request | One confirmed whole-case read | Per day |
|---|---|---|---|---|
| AI Included (monthly $39 / yearly $389.99) | 2,000 | 400 | 600 | 1,500 |
| AI Pro (monthly $99 / yearly $989.99) | 6,000 (yearly: 5,400) | 400 | 3,000 | 4,000 |

* **Allowance month = anniversary month.** It starts at the purchase of the current subscription
  period (the renewal for monthly plans; the start of the year for yearly plans; the moment of an
  upgrade) and resets on that day every month (clamped to short months). Yearly plans get the same
  monthly allowance every month. Billing grace never opens a new month. Unused allowance does not
  carry over.
* **Credit packs** (500 credits $9.99, 2,000 credits $34.99, consumable) **never expire**. Bought with an
  AI plan, they are spent after the month's allowance (oldest first). Such a pack belongs to
  the Apple account's subscription group: the app buys it with `appAccountToken` =
  UUIDv5-layout(SHA-256("kals-credits:" + originalTransactionId)) and the relay credits it only to that
  subscription — so the balance survives reinstalling, another Mac, renewals, upgrades and
  resubscribing. A refunded/revoked pack loses its remaining credits (App Store Server Notification,
  re-checked with Apple, or the app reporting the refund).
* **Pay as you go** (owner decision 2026-11-15): the same packs bought **without any AI plan** (no subscription, or
  Workbench). The app makes one random UUID (the *AI account token*), keeps it in the Mac's Keychain and sets it as
  `appAccountToken` on every pack it buys without an AI plan. The relay keeps those packs on the account
  `token:<uuid>` (Sandbox: `sandbox-token:<uuid>`, so free TestFlight packs never reach a Production account):
  * the credential is the pack's own StoreKit **signed transaction** (verified exactly like a subscription's, see
    step 0). A pack's JWS with no `appAccountToken`, or one Apple signed after a refund, is refused;
  * `/v1/topup` re-checks the pack with Apple in the credential's environment and credits it **once per
    transactionId** — only when its `appAccountToken` is the credential's;
  * spending (status, a question, a transcription) needs the credential's pack **on the relay's record, for that
    account, not refunded**; a refunded pack (App Store Server Notification or the app's report) loses its remaining
    credits and opens nothing any more;
  * **no monthly allowance** — pack credits only; one request 400 credits, a confirmed whole-case read 600 (as AI
    Included); `PAYG_DAILY_CREDITS` per UTC day (default 1,500; Sandbox also capped at `SANDBOX_DAILY_CREDITS`); the
    global cap, the size limits and the refusal codes as for the plans (`credits-used` and `daily-limit` in
    pay-as-you-go words);
  * on a new Mac the app reads the token back from the packs' `appAccountToken` (StoreKit lists finished consumables
    because the app's Info.plist sets `SKIncludeConsumableInAppPurchaseHistory`), so the balance appears again. The
    relay's per-transaction crediting means a pack is never credited twice; the app never adds credits itself.
  * A pay-as-you-go pack is never credited to a plan, and a plan's pack never to a token account. Credits on the
    token account stay there (they are spent whenever no AI plan is active); the plan's credits and packs are used
    while a plan is active.
* Workbench ($4.99 / $39.99, 14-day free trial) has no relay credits; its Online AI uses the person's own key, or pay as
  you go.

## What it does per request
0. **Checks who is asking (SEC-05).** The app sends the AI subscription's StoreKit 2 **signed transaction**
   (a JWS, header `x-kals-signed-transaction`) — never a bare transaction number, which is not a secret
   (it is on App Store receipts) and is refused. `src/jws.ts` verifies it with no dependencies: the `x5c`
   chain must end in **Apple Root CA - G3** (pinned byte for byte; SHA-256 `63343abf…3e9179`), each
   certificate must be signed by the next and valid at the signing date, the intermediate and leaf must
   carry Apple's marker extensions (1.2.840.113635.100.6.2.1 / .6.11.1), the JWS must be ES256 with the
   leaf's key, and the payload must name this app's `BUNDLE_ID`, an allowed environment (`Production`,
   `Sandbox`; `APPLE_ENVIRONMENTS` narrows it; local Xcode testing is never accepted), no revocation, and
   an expiry no more than 16 days past (Apple's longest billing grace). A verified token is remembered
   for 5 minutes per `originalTransactionId` (a different token naming the same number is verified
   afresh). Only then is Apple asked, in the token's own environment.
   Only an AI subscription's transaction is a credential: a credit pack's or a Workbench transaction is
   refused, and of Apple's answer only the subscription the credential names counts.
1. Asks Apple (App Store Server API) which AI plan is active and its current period (cached 10 minutes).
   **Sandbox** (TestFlight, App Review) subscriptions renew every few minutes, so a Sandbox subscriber's
   allowance period is the UTC day instead of the anniversary month: one allowance per real day of
   `SANDBOX_DAILY_CREDITS` credits (default 100; also its daily limit; `0` gives Sandbox no credits).
   Production is unchanged.
2. Estimates the **worst case**: input tokens (characters ÷ 3 + 64, images at 1,600 tokens) × the
   dearest input rate the request could be billed at (×2 if it asks for a 1-hour cache write, ×1.25 for
   a 5-minute one) + `max_tokens` (capped at 24,000) × the output rate.
   Text in other scripts (200 or more non-ASCII characters) is reserved for Anthropic's own count of exactly
   that request (`/v1/messages/count_tokens`, free, no reply generated), never below the estimate; if the count
   cannot be had, for the byte ceiling (one token per UTF-8 byte at most) — so a Hindi, Chinese or Arabic request
   is never reserved below what it costs (review 2026-12-12).
   Only `text` and `image` content blocks are forwarded (what the app sends); any other block type (a
   `document`, tool results…) cannot be sized in advance and is refused (`bad-request`, 400).
3. Refuses (`too-costly`, 413) if that exceeds 400 credits — or the plan's case limit when the app sent
   `x-kals-large-read: confirmed` (only after the person confirmed the estimate).
4. Reserves the worst case against the global cap (refused with `capacity-paused` once 90 % of it is
   spent), then from the subscriber: the day's limit (`daily-limit`), the month's allowance, then credit
   packs (`credits-used` when it does not fit — nothing is sent, nothing is truncated).
   The month's allowance is taken in one transaction (a D1 batch), so busy moments never move a charge onto
   packs while allowance is left. Packs follow the person (review 2026-12-12): a pack bought with a plan is still
   spent after the plan lapses (its own signed transaction is the pay-as-you-go credential), and a plan request
   that carries a pay-as-you-go pack's signed transaction in `x-kals-pack-transaction` spends those packs after
   the plan's allowance and its own packs.
5. Forwards with the model and output ceiling fixed here.
6. Reads `usage` (input, cache writes 5m/1h, cache reads, output incl. thinking) and charges the
   **actual** cost — rounded up to whole credits, at least 1, never more than reserved — and gives the
   rest back. A provider failure gives everything back. If the provider does not answer at all, the
   reply is `provider-unavailable` (502): the request may have reached it, and no credits are charged.
7. Returns the provider's reply with a `kals` receipt: `charged`, `reserved`, `allowanceLeft`, `topUps`,
   `periodEndsAt`, the day's use and the plan's limits.

Model: **Claude Opus 5.5** (`claude-opus-5-5`, `ANTHROPIC_MODEL` in `wrangler.toml`). Thinking is always on for this
model, so the relay never sends a `thinking` field; it always sends `output_config.effort` (the app's low/medium/high,
else `high` — Opus 5.5's own default would be `medium`); it never forwards `tools`/`tool_choice` (forced tool use is
refused by this model).

Rates (`ANTHROPIC_RATES`, multipliers of the input price): claude-opus-5-5 $4 / MTok input, $20 / MTok output, cache
write 5-min 1.25× ($5), 1-hour 2× ($8), cache read 0.05× ($0.20), batch 50 %. claude-opus-5 and claude-opus-4-8
($5 / $25, cache read 0.1×) are in the table because Anthropic's server-side fallback (`fallbacks: "default"`) may answer
a declined request with one of them: the worst case is **reserved at the dearest of these** (so a fallback never costs
more than was reserved) and a reply is **charged at the rates of the model that answered** (its `model` field).
Credits are unchanged (1 credit = US$0.01 of provider cost); a credit now buys 25 % more Opus tokens. Transcription (Gemini) is metered in credits too, against its
own cap. Settlement runs under `waitUntil`, so it finishes even if the app disconnects.

## Owner setup (one time, ~20 minutes)
1. Create a free Cloudflare account. Then, in this folder: `npx wrangler login`.
2. `npx wrangler d1 create kals-relay` — copy the printed `database_id` into `wrangler.toml`.
3. `npm run db:init` (pay as you go needs no schema change; a relay initialised before 2026-11-15 keeps its database)
4. Secrets (each command asks for the value):
   - `npx wrangler secret put ANTHROPIC_API_KEY` — from console.anthropic.com. Set a monthly spend limit
     there at or above `GLOBAL_CAP_USD`.
   - `GEMINI_API_KEY` — **leave unset** (owner decision 2026-12-07, LS33): recordings are transcribed on the Mac only and
     the app does not offer online transcription, whatever `/v1/sellable` reports. Turning it on later needs an app build
     with `AIIncludedRelay.onlineTranscriptionReleased` set and updated terms, privacy policy, privacy label and listing.
   - `npx wrangler secret put APPLE_ISSUER_ID`, `APPLE_KEY_ID`, `APPLE_PRIVATE_KEY` — App Store
     Connect ▸ Users and Access ▸ Integrations ▸ **In-App Purchase** key (paste the whole .p8 file).
5. The global cap: `GLOBAL_CAP_USD` in `wrangler.toml` `[vars]` only (100 at deployment, 2026-12-04; it must stay at least about 70, or no AI plan is sellable — plans are sold only while the month's spend plus the largest included read, US$60, fits under the 90 % stop: at 100, sales stop after about US$30 of the month's spend, so raise it before the public release). To raise it,
   edit it and `npm run deploy` — before releasing the app to the public. Do not also create a secret with the
   same name (Cloudflare does not allow a var and a secret with one name).
6. `npm run deploy` — the printed address (deployed 2026-12-04: `https://kals-ai-relay.kalsmritikosh-ai-relay.workers.dev`)
   is the one the app is built with (`AIIncludedRelay.host`).
7. Optional: `PAYG_DAILY_CREDITS` in `wrangler.toml` `[vars]` (pay-as-you-go credits per UTC day; default 1,500).
8. App Store Connect ▸ the app ▸ App Information ▸ **App Store Server Notifications** (Version 2),
   production and sandbox URL: `https://kals-ai-relay.kalsmritikosh-ai-relay.workers.dev/v1/apple-notifications`
   (refunded credit packs are then removed promptly).

## Retention and requests
A daily job (cron in `wrangler.toml`) deletes monthly counts older than 13 months, day counts after
40 days, credit packs that are used up (or refunded) 25 months after purchase — **a pack with credits
left is never deleted** — and Apple's status answers (`status_cache`: the plan tier, the period's start and end, yearly or
not) after a day. If a subscriber asks for their
record to be deleted (they give their App Store order number; find the original transaction id in
App Store Connect): `npx wrangler d1 execute kals-relay --remote --command "DELETE FROM allowance WHERE sub='<id>'; DELETE FROM daily WHERE sub='<id>'; DELETE FROM topups WHERE sub='<id>'; DELETE FROM status_cache WHERE sub='<id>'; DELETE FROM batch_holds WHERE sub='<id>'"`
(this also deletes their remaining pack credits and any open reservation — say so first). A **pay-as-you-go** buyer gives the order number of
one of their packs: `SELECT sub FROM topups WHERE transaction_id='<pack transaction id>'` gives the account
(`token:<uuid>`); then `DELETE FROM daily WHERE sub='<account>'; DELETE FROM topups WHERE sub='<account>'; DELETE FROM batch_holds WHERE sub='<account>'`.
`batch_holds` keeps, per open reservation, the account, the batch id (or `live:<provider>:<uuid>` for a request being
answered), the period, day and month counted, the worst case reserved and where its credits came from — no content; a row
is deleted when its request is settled, and the daily job clears one left unsettled (a live hold after an hour, a batch
nobody fetched after two days).

## Tests
`npm test` (Node ≥ 23.6, no dependencies, no network). Signed transactions are made with a TEST-ONLY
chain (`test/fixtures/test-signing-chain.json`, generated with openssl — not Apple's certificates) whose
root the tests inject; production trusts Apple's root only. Covered: bare numbers refused, forged /
re-signed / tampered / foreign-bundle / Xcode / revoked / expired / mis-dated tokens refused before Apple
is asked, the pinned root, the verification cache, refusals, the model and ceiling, actual-cost charging with
cache splits, reservation and refund, provider failure, allowance then packs, packs never expiring and
bound to their subscription, refunded packs and notifications, the global cap under 40 concurrent
requests and the 90 % stop, the daily limit and the large-read limit, yearly anniversary months and
grace, upgrade to AI Pro, Gemini metering, retention, and that nothing a request contains is stored. Pay as you go:
pack-only credit and spend, credited once, credits-used at zero, refund (notification and app report), a mismatched
token refused, forged / foreign / Xcode / mis-dated pack credentials refused before Apple is asked, a subscriber's packs
still credited to the subscription, the Sandbox account and ceiling, `PAYG_DAILY_CREDITS`, the global cap and size
limits, retention, and AI-blocked storefronts.
