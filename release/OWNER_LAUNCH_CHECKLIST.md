# Owner launch checklist — Investigations Made Easy v1 (Mac App Store)

_Prepared 2026-11-04 by an agent. Every step here needs the owner (Apple account, money, signing, legal acceptance) — the agent
cannot do them. Do them in this order; each step says where to click or what to type. Testing is simulation-only by owner
decision 2026-11-04 (no paid live testing); the owner funds US$20 on the relay's Anthropic key for Apple's reviewer._

Names used everywhere: seller / publisher / copyright **Shrabani Sasmal** (individual account) · support **sasmalgiri@gmail.com** ·
bundle ID `ecosanskritiinnovation.Kalsmritikosh` · repository `github.com/sasmalgiri/kalsmritikosh` (public).

**Owner decisions 2026-12-12** (recorded by the agent; `SHIP_DECISIONS.md`): the publisher is **Shrabani Sasmal**; the terms and
in-app notices are shown in the ten interface languages as machine translations, with the English text governing; the app
ships **without a lawyer's review** and **without owner checking** (pilot, native/practitioner review of the translations and
packs, a VoiceOver check by a person, an 8 GB Mac run and a live blind run are waived) — the honest disclosures stay: the
translations are unreviewed machine drafts and the procedure packs are not practitioner-checked; `.avi`/`.mkv`/`.webm` handled
as far as macOS allows (below); Highest Precision adds a text-only reading and the page-picture re-read cost is accepted.

---

## 1. Apple Developer Program (individual)

1. https://developer.apple.com/programs/enroll/ ▸ sign in with the Apple Account of **Shrabani Sasmal** ▸ enrol as
   **Individual** ▸ pay the annual fee. The App Store "Seller" will be the legal name on this account — it must read
   exactly "Shrabani Sasmal".
2. **Verify the Team ID** (release decision 2026-11-04, item 7): developer.apple.com ▸ Account ▸ **Membership** (Membership
   details) for **Shrabani Sasmal**'s account, and note the Team ID shown there. The project and `StoreKit/Kalsmritikosh.storekit`
   currently carry **`6TPTCJD42Q`**. **If Shrabani's Team ID differs from `6TPTCJD42Q`, tell the agent before archiving** — the
   signing team of every target and the App Group (`6TPTCJD42Q.ecosanskritiinnovation.Kalsmritikosh`, used by the app and its Share
   extension) must change with it. Do not change the project yourself; the agent was told not to change it until you confirm.

## 2. Agreements, tax and banking

1. https://appstoreconnect.apple.com ▸ **Business** (Agreements, Tax, and Banking) ▸ **Paid Apps** ▸ Review and accept.
2. **Bank account:** add the account in Shrabani Sasmal's name (IFSC / SWIFT for an Indian account).
3. **Tax forms:** U.S. Form **W-8BEN** (individual, India resident; claim the India–US treaty, Article 12) — and any other forms
   the page lists for your storefronts.
4. **Contacts:** Senior Management, Finance, Technical, Legal — all may be Shrabani Sasmal / sasmalgiri@gmail.com.
5. Wait until the Paid Apps agreement shows **Active** (can take a day or more). Subscriptions cannot be sold before that.

## 3. App Store Small Business Program (15 % commission)

https://developer.apple.com/app-store/small-business-program/ ▸ **Enroll** (Account Holder, after the Paid Apps agreement is
accepted) ▸ declare no associated developer accounts ▸ submit. Takes effect from the next fiscal month after approval.

## 4. App record and products

1. App Store Connect ▸ **Apps** ▸ **+** ▸ New App ▸ Platform **macOS** ▸ Name **Investigations Made Easy** ▸ Primary language
   English (U.S.) ▸ Bundle ID `ecosanskritiinnovation.Kalsmritikosh` (register it first under Certificates, Identifiers &
   Profiles ▸ Identifiers if it is not offered; enable **App Groups** and **In-App Purchase**) ▸ SKU `kalsmritikosh-mac-1`.
2. **App Information:** category Productivity / Business; **Content Rights:** "contains third-party content" → Yes, you have
   the rights (MIT-licensed BGE models; public-domain sample cases); **Age Rating:** fill the questionnaire honestly
   ("Unrestricted Web Access: Yes"), then choose **18+**.
3. **Pricing and Availability:** Free; all territories (Online AI switches itself off in the 13 blocked storefronts, and only
   Workbench is sold there — see step 4).
4. **Subscriptions and credit packs:** follow `release/IAP_SETUP.md` §1–§3 exactly (six subscriptions in one group with
   levels, Workbench's 14-day free intro offer only, two consumables, 3-day billing grace, Family Sharing off). Prices (release
   decisions 2026-11-04): US Workbench $4.99 / $39.99, AI Included $39 / **$389.99**, AI Pro $99 / **$989.99**, packs $9.99 /
   $34.99; **India overrides** Workbench ₹249 / ₹1,999, AI Included ₹3,499 / ₹34,999, AI Pro ₹8,999 / ₹89,999, packs ₹899 /
   ₹2,999 (Apple's storefront prices include GST). **Confirm in the price picker that $39.00 and $99.00 exist** as US points
   (IAP_SETUP §6.1); if not, tell the agent which points you chose.
   **Remove the 13 AI-blocked storefronts** — CHN, HKG, MAC, RUS, BLR, VEN, AFG, MMR, YEM, IRN, PRK, SYR, CUB — from the
   **availability of the four AI subscriptions and both credit packs** (each product ▸ Availability). Leave Workbench available.
   The app already hides the AI plans, the packs and the own-key option for App Store accounts of those countries.
   **Pay as you go (owner decision 2026-11-15):** no new product — the same two packs are now also sold without a subscription.
   Update both packs' descriptions and review note to `release/IAP_SETUP.md` §3, and set App Store Server Notifications (§4) so
   refunds remove pack credits.
5. **In-App Purchase key** for the relay: `release/IAP_SETUP.md` §5 (download the `.p8` once; note Key ID and Issuer ID).
6. **App Privacy:** enter the answers in `release/APP_PRIVACY_LABEL.md`; Privacy Policy URL
   `https://sasmalgiri.github.io/kalsmritikosh/privacy.html`.

## 5. Deploy the relay (Cloudflare) and fund the reviewer's usage

> **DONE 2026-12-04** — relay `https://kals-ai-relay.kalsmritikosh-ai-relay.workers.dev` (D1 `kals-relay`, APAC);
> `GLOBAL_CAP_USD = "100"` (it must stay ≥ ~70 or no AI plan is sellable; raise to 300 at public launch);
> secrets set: `ANTHROPIC_API_KEY` (Claude key "kals-relay", **expires 1 April 2027 — renew before then**: new key →
> `npx wrangler secret put ANTHROPIC_API_KEY` → delete the old key), `APPLE_ISSUER_ID`, `APPLE_KEY_ID` (WBU3F9GAUX),
> `APPLE_PRIVATE_KEY` (keep the `.p8` backed up offline — Apple will not let it be downloaded again). `GEMINI_API_KEY`
> **not set** — owner decision 2026-12-07: recordings are transcribed on the Mac only; online transcription is not offered (the app
> hides it and the terms, privacy policy and listing say so) until the owner decides otherwise. Checked: `/v1/sellable` →
> `{"sellable":true}`; a question with no subscription → 402 `not-subscribed`. Still owner-side: App Store Server
> Notifications URL (below), Anthropic auto-reload/limit before public launch.

In Terminal, in the repository's `relay/` folder (Node ≥ 23.6 for the tests):

```
cd relay
npm test                                   # expect: pass 20, fail 0
npx wrangler login                         # free Cloudflare account
npx wrangler d1 create kals-relay          # copy the printed database_id into wrangler.toml
npm run db:init
npx wrangler secret put ANTHROPIC_API_KEY  # console.anthropic.com ▸ API Keys ▸ Create key (publisher's account)
npx wrangler secret put GEMINI_API_KEY     # aistudio.google.com ▸ API key in a billing-enabled project
npx wrangler secret put APPLE_ISSUER_ID
npx wrangler secret put APPLE_KEY_ID
npx wrangler secret put APPLE_PRIVATE_KEY  # paste the whole .p8
npm run deploy                             # note the address: https://kals-ai-relay.kalsmritikosh-ai-relay.workers.dev
curl https://kals-ai-relay.kalsmritikosh-ai-relay.workers.dev/v1/sellable   # expect {"sellable":true}
```

- **Anthropic money:** console.anthropic.com ▸ **Billing** ▸ buy **US$20** of credit; turn **auto-reload off**; ▸ **Limits** ▸
  monthly spend limit **US$20**. The relay stops new AI work at 90 % of `GLOBAL_CAP_USD` (US$18), so the console limit is the
  last backstop. `GLOBAL_CAP_USD` is set in **one place only**: `[vars]` in `relay/wrangler.toml` (`"20"` for App Review). Do
  **not** also create a secret with that name (Cloudflare refuses a var and a secret with the same name); change it by editing
  `wrangler.toml` and running `npm run deploy`.
- **Gemini (transcription): not used** — owner decision 2026-12-07: leave `GEMINI_API_KEY` unset; recordings are transcribed on
  the Mac only and the app does not offer online transcription. Turning it on later needs a new app build and updated terms,
  privacy policy, privacy label and listing (then: a billing-enabled Google Cloud project with a US$5 budget alert,
  `GEMINI_BUDGET_USD = 5` in `wrangler.toml`).
- **Server Notifications:** App Store Connect ▸ the app ▸ App Information ▸ App Store Server Notifications ▸ Production and
  Sandbox URL `https://kals-ai-relay.kalsmritikosh-ai-relay.workers.dev/v1/apple-notifications`, **Version 2**.

## 6. Put the relay host into the app

**Already done — nothing to fill in** (checked 2026-12-08). The host `kals-ai-relay.kalsmritikosh-ai-relay.workers.dev`
(the relay deployed 2026-12-04) is set in code in the **two** places, which match:

- `Kalsmritikosh/Routing/Providers/Online/AIIncludedRelay.swift` — `public static let host = "kals-ai-relay.kalsmritikosh-ai-relay.workers.dev"`
- `KalsmritikoshNetworkHelper/KalsmritikoshNetworkHelper.swift` — `static let relayHost = "kals-ai-relay.kalsmritikosh-ai-relay.workers.dev"`

`bash ci/guards/relay-host-match.sh` checks they agree (the release check-up of 2026-12-08 records it passing), and the
review notes in `release/APP_STORE_LISTING.md` already name this host. If the relay ever moves to another address, change
both lines, re-run that guard and commit — a product-code change, so a **new candidate** (step 9 re-runs the checks on it).

## 7. Host the privacy policy, terms and support pages (GitHub Pages)

1. Merge the release branch into `main` (the agent prepares the PR; you approve and merge).
2. github.com/sasmalgiri/kalsmritikosh ▸ **Settings** ▸ **Pages** ▸ Source **Deploy from a branch** ▸ Branch `main`, folder
   **/docs** ▸ Save.
3. After a minute, open https://sasmalgiri.github.io/kalsmritikosh/privacy.html, …/terms.html and …/support.html and check the
   date line reads "7 December 2026" and "Shrabani Sasmal". The ten machine translations of the terms are published with them
   (`terms-de.html`, `terms-es.html`, `terms-fr.html`, `terms-hi.html`, `terms-it.html`, `terms-ja.html`, `terms-ko.html`,
   `terms-pt-BR.html`, `terms-zh-Hans.html`, `terms-zh-Hant.html`); the app's Terms link opens the one in its interface language. (If the repository should not be public, use another host and
   change the three URLs in `release/APP_STORE_LISTING.md`.)

## 8. Sign, archive and upload (Xcode)

1. Xcode ▸ Settings ▸ Accounts ▸ **+** ▸ add Shrabani Sasmal's Apple Account.
2. Open `Kalsmritikosh.xcodeproj` ▸ target **Kalsmritikosh** ▸ Signing & Capabilities ▸ Team = Shrabani Sasmal; "Automatically
   manage signing" on. Repeat for **KalsmritikoshNetworkHelper**, **KalsmritikoshClipper**, **KalsmritikoshShare**.
3. Scheme **Kalsmritikosh** ▸ Product ▸ Destination **Any Mac** ▸ **Product ▸ Archive** (Release configuration).
4. Organizer ▸ the archive ▸ **Validate App** ▸ App Store Connect ▸ automatic signing ▸ fix anything it reports.
5. **Distribute App** ▸ **App Store Connect** ▸ Upload. (Notarisation is not needed for Mac App Store distribution — Apple
   re-signs the build. Notarise only if you also hand out a copy outside the store.)
6. Record the candidate commit, the archive's version/build and the upload's build number in
   `release/approvals/distribution-archive.md` (and the agent writes `release/artifacts/distribution-archive.json`).

## 9. Release check on the frozen candidate

```
bash scripts/release-check.sh
```

The human gates need records **you** write in `release/approvals/<gate>.md` (format in `release/approvals/README.md`):
`legal-privacy` and `publisher-decision`. By your decision of 2026-11-04 (ship without live accuracy measurement; recorded then as "ship
with Opus 5" — since your decision of 2026-11-06 the AI plans answer with Claude Opus 5.5 and an own key stays on Opus 5) `accuracy-adjudication`, `practitioner-review` and `user-evaluation` are no longer gates; the agent reviews stay as
evidence in `docs/agent-reviews/`. Never sign a record for a commit other than the one you upload.

## 10. TestFlight (optional, free)

App Store Connect ▸ the app ▸ **TestFlight** ▸ the uploaded build ▸ Internal Testing ▸ add yourself ▸ install with the TestFlight
app on the Mac. Sandbox purchases there are free; AI requests do spend the relay's capped budget.

## 11. Submit

App Store Connect ▸ the app ▸ macOS App ▸ version **1.0**:

1. Paste from `release/APP_STORE_LISTING.md`: promotional text, description (plain text), keywords, support URL, marketing URL,
   What's New, copyright `2026 Shrabani Sasmal`.
2. Screenshots: the eight listed there (2880×1800).
3. **Build:** select the uploaded build; answer export compliance (already declared in the build: no non-exempt encryption).
4. **In-App Purchases and Subscriptions:** attach all eight products — **only if** step 6 put the relay host into this build.
5. **App Review Information:** no sign-in required; contact Shrabani Sasmal, phone, sasmalgiri@gmail.com; paste the review
   notes (with the real relay host). Check that steps 3 and 6 of the notes include the one-step AI setup the reviewer sees after
   buying AI Included or saving a key ("Allow AI to read case documents you permit" — it turns on Online mode, "Use AI to write
   answers" and the document terms), and that step 4 (the case permission sheet) follows it; without that step the reviewer gets
   search results and no AI (Guideline 2.1).
   Also confirm, before you submit, that the Sandbox account you name for App Review is in a storefront where Online AI is
   offered (not one of the 13 blocked ones), or the AI plans will not be shown to the reviewer.
6. **Version release:** "Manually release this version".
7. **Add for Review** ▸ **Submit**.

## 12. After approval — raise the cap FIRST, then release

- **Global spend cap — before you press Release (release decision 2026-11-04, item 6; legal review LS8).** `GLOBAL_CAP_USD=20`
  is only for App Review traffic. **Before releasing the version to the public, set it to about US$25 × the number of AI
  subscribers you expect** this month (e.g. 40 expected subscribers → 1000), and raise it as subscribers grow — otherwise one
  subscriber can pause every AI plan until the 1st while fees are still charged. At US$20 a single AI Included subscriber (2,000 credits = US$20 of
  Claude cost) could use the whole service's month; US$25 per subscriber covers an AI Included allowance plus some packs — if many subscribers are on AI Pro (6,000 credits = US$60 monthly, 5,400 = US$54 yearly), size the cap up for
  them. Raise the Anthropic console spend limit to at least the cap and add credit. How: edit `GLOBAL_CAP_USD` in
  `relay/wrangler.toml` `[vars]`, then `cd relay && npm run deploy` — takes effect immediately.
- **Then release** the version (manual release).
- **Watch `/v1/sellable`** — `curl https://kals-ai-relay.kalsmritikosh-ai-relay.workers.dev/v1/sellable` (or the app's plan screen) — at least weekly and after
  each cap change: `false` means 90 % of the cap is spent, AI plans
  are no longer offered to new buyers and new AI requests are refused until the 1st (UTC) or until you raise the cap.
- Check console.anthropic.com ▸ Usage weekly against Apple's proceeds.
- Consider turning off the relay's Sandbox acceptance after review (today it accepts Sandbox and TestFlight transactions, which
  spend the real budget) — ask the agent for a flag.
- Subscriber deletion requests: `relay/README.md` ▸ "Retention and requests".
- **Lawyer review — decided 2026-12-12: the owner ships without counsel.** The terms, privacy policy, privacy label and listing
  were prepared and reviewed by agents, not counsel (`docs/agent-reviews/legal-privacy.md`); the open counsel item LN21 (how long
  Anthropic keeps Message Batches results against the "within 30 days" wording) is accepted as is
  (`release/approvals/legal-privacy.md`). A review stays possible later — the India tax/GST position, the AI-provider
  disclosures (App Review 5.1.2(i)) and the "not linked" privacy-label reading (`release/APP_PRIVACY_LABEL.md`) are where it
  would matter most.

## Decisions for the owner

- **Video files `.mkv`, `.avi`, `.webm` — owner 2026-12-12: "the app should read them", no third-party dependency.** Done
  as far as macOS allows (measured on this Mac, macOS 27.2, 2026-12-12, with files built byte by byte in
  `KalsmritikoshTests/VideoContainersTests.swift`; no FFmpeg is installed and none is used):
  - **`.avi`** — AVFoundation lists AVI among the formats it opens (`public.avi`) and opens the file: its length and its sound
    track are read, and it goes through the same reader as `.mp4`/`.mov` (sound taken out, transcribed on this Mac, timecodes
    cited). On our hand-made uncompressed-PCM test file macOS opened the file but would not hand over the sound; then the
    document says plainly "its sound could not be read on this Mac — macOS opened the file but could not take its sound out".
    Real AVI files from cameras (MJPEG/PCM, DivX/Xvid with MP3) have not been tried; each one either transcribes or carries
    that line, never silence.
  - **`.mkv` and `.webm`** — AVFoundation cannot open them ("This media format is not supported"). They are now recognised
    (by name and by their first bytes), kept as a known document with what the file's own header says — its kind, length and
    tracks with their codec names (`MatroskaInfo`, no third-party code) — and the line "its sound could not be read on this
    Mac — macOS cannot open the Matroska (.mkv) / WebM format, so it was not transcribed"; Sources shows "Sound not read on
    this Mac". `.wmv` and `.flv` are unchanged (not recognised).
  - **Still your decision:** transcribing the sound of `.mkv`/`.webm` needs a decoder that macOS does not have — a bundled
    third-party library (e.g. FFmpeg/libav or libwebm + an Opus/Vorbis decoder: licence, App Store review weight, more code
    touching untrusted files). Until you decide, the person converts such a file to `.mp4` to have it transcribed.
