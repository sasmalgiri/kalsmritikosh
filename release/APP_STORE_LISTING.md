# Investigations Made Easy — App Store Listing

_The ONLY paste source for App Store Connect (`APP_STORE_METADATA.md` is superseded). Updated 2026-11-04 for the candidate
`investigations-next` @ `7bb6323b`: plans and credits (owner decisions 2026-11-04), the whole-case reader with permission once per
case, offline search results, simulation-only testing (owner decision 2026-11-04). Every sentence stays inside the "Do NOT claim"
checklist at the end and the locked contract in `SHIP_DECISIONS.md`. Claim fragments registered in `CLAIMS_APP.md` are checked by
`ci/guards/app-claims-coverage.sh` — reword them only together with that file. Agent-prepared, not counsel-reviewed._
_2026-11-06 (owner scope decision, `docs/IME_Core_and_Add_On_Scope_2026-11-06.md`): the copy describes the core workflow by its
outcomes and names specialist tools as optional; it no longer counts jobs. No price, plan or entitlement changed._

Related: privacy answers → `release/APP_PRIVACY_LABEL.md`; products → `release/IAP_SETUP.md`; owner steps →
`release/OWNER_LAUNCH_CHECKLIST.md`.

## Metadata

| Field | Value |
|---|---|
| Name (≤30) | **Investigations Made Easy** (28). The owner's full phrase "Investigation documentation made easy" opens the description. |
| Subtitle (≤30) | `Private case files, cited` (25) |
| Primary / secondary category | Productivity / Business |
| Age rating | **18+** (owner decision 2026-11-02). Questionnaire: answer honestly; "Unrestricted Web Access: **Yes**" (web capture); then set the age to 18+. Reasons: Anthropic restricts minors (Claude is the only AI offered since 2026-11-04), and the Terms and the first-launch agreement (2026-12-24) describe an aid for adults. |
| Seller / copyright | `© 2026 Shrabani Sasmal` — exactly the individual Apple Developer account name, everywhere (site, terms, policy, app). |
| Support email | sasmalgiri@gmail.com |
| Price | Free download; one auto-renewable subscription group (Workbench, AI Included, AI Pro, Highest Precision) + two credit packs, also sold without a subscription (pay as you go, 2026-11-15) — `release/IAP_SETUP.md` |
| Export compliance | `ITSAppUsesNonExemptEncryption = NO` in the build (Apple OS crypto only; SHIP_DECISIONS 2026-10-17) |
| Availability | The app: all storefronts. Online AI is switched off inside the app (and refused by the relay) for App Store accounts in CHN, HKG, MAC, RUS, BLR, VEN, AFG, MMR, YEM, IRN, PRK, SYR, CUB; the app itself still works there without AI. **In those 13 storefronts only Workbench is sold**: the four AI subscriptions and both credit packs are removed from their availability in App Store Connect (`release/IAP_SETUP.md` §2–§3), and the app hides the AI plans, the packs and the own-key option there (release decisions 2026-11-04). |

**Keywords (≤100 chars):** `investigation,case,evidence,interview,exhibit,chronology,custody,hr,fraud,compliance,report,private` (99)

## URLs

- **Privacy Policy URL:** https://sasmalgiri.github.io/kalsmritikosh/privacy.html
- **Support URL:** https://sasmalgiri.github.io/kalsmritikosh/support.html
- **Marketing URL:** https://sasmalgiri.github.io/kalsmritikosh/
- **Terms of Use (EULA):** https://sasmalgiri.github.io/kalsmritikosh/terms.html — add this link at the end of the description
  (App Review 3.1.2 requires a functional EULA link in the metadata) and, optionally, as a custom EULA in App Store Connect.

## Promotional text (≤170 chars)

> Run an investigation from intake to findings on your Mac. Ask AI about a case and every statement it makes is checked against
> the exact source line. You decide.

## Description

_Plain text (App Store Connect does not render Markdown). Keep each paragraph on one line here (the claims guard matches fragments line by line). Limit 4,000 characters — 3,910 on 2026-12-22 (it was 4,259, over the limit, before release list A8 tightened it)._

> Investigation documentation made easy.
>
> Investigations Made Easy is a private, on-device case file for investigators in HR, compliance, fraud, insurance, law, journalism and research. It organises, finds and documents; every finding is yours to make.
>
> Run the whole case — intake, plan, evidence and exhibits, interviews, evidence for and against each allegation, your finding and closure — in one case log.
>
> Point it at your folders of documents and email. It builds a structured record — people, dates, events, facts — and answers your questions citing the exact source passages; when no passage supports an answer, it says so.
>
> Ask AI about a case — with your permission, once per case. With an AI plan or your own Anthropic key, Claude reads a whole case; first the app lists which documents would go to Anthropic (privileged material never does) and the cost. Every AI statement is checked against the exact source line it cites; what cannot be matched is left out.
>
> Private by design. The app itself has no network access, and the knowledge base is encrypted on disk. No account, no sign-in, no analytics. With AI, only the documents of a case you allow go to Anthropic (recordings are transcribed on your Mac); without AI, nothing leaves your Mac.
>
> • Built for AI. Without AI it still takes documents in, searches them and makes cited PDF/Word/CSV reports, but does not read what they mean — conflicts in sentences, clauses and answers need AI.
> • Documents, email (including Outlook MSG and PST), chat exports, Cellebrite reports, scans and recordings
> • Search and ask across everything — answers come with clickable citations
> • Timelines, contradictions and gaps between documents; follow the money with sources
> • Optional Online lookups: exchange rates, sanctions, registries, court records
>
> Plans (auto-renewing; your storefront's price is shown in the app):
> • Workbench $4.99/month or $39.99/year — every feature on your Mac; optional Online AI with your own Anthropic key, billed by Anthropic. Eligible new subscribers can try every Workbench feature free for 14 days (no AI credits), then the Workbench price.
> • AI Included $39/month or $389.99/year — Workbench plus 2,000 AI credits a month.
> • AI Pro $99/month (6,000 credits a month) or $989.99/year (5,400 a month) — plus larger whole-case reads.
> • Highest Precision $249/month (15,000 a month) or $2,489.99/year (13,500 a month) — every answer read twice, every page read as an image; more checks, not certainty.
> • Credit packs of 500 ($9.99) or 2,000 ($34.99), no subscription needed; they never expire and pay for Online AI questions only.
> • 1 credit = US$0.01 of AI cost; each request is charged what it actually cost. No trial on the AI plans or the packs. Where Online AI is not offered, only Workbench is sold.
>
> Payment is charged to your Apple Account. Subscriptions renew automatically unless cancelled at least 24 hours before the period ends; manage or cancel in your Apple Account settings. When a plan ends, your cases stay readable and exportable.
>
> AI answers need an AI plan or your own Anthropic key, one setting ("Allow AI to read case documents you permit") and macOS 26 or later.
>
> English only in this version; documents in any language are kept and searched. Known limits: Hindi speech is written in Latin letters; Arabic speech needs an Arabic recogniser on the Mac; broken Bengali or Tamil PDF text is flagged, not re-read; handwriting cannot be told from print, so scans wait for a person's check unless Online judged them printed.
>
> An investigation aid for adults (18+). It organises and cites your evidence; it does not decide findings, guilt or outcomes — you do. AI output can be incomplete or wrong; verify against the cited originals. Not legal, financial or professional advice.
>
> Terms of Use: https://sasmalgiri.github.io/kalsmritikosh/terms.html · Privacy: https://sasmalgiri.github.io/kalsmritikosh/privacy.html

## What's New (version 3.1)

_Version 3.1 (build 4), one universal app (owner decision 2026-12-26, "make both same"): the same record gains the iOS
platform; Mac 3.0 (3) was the previous upload. Earlier: 3.0 "both" (2026-12-26), 2.0 (2026-12-25)._

> Now on iPhone and iPad too: the same app, the same cases and the same plans (one purchase covers both). On the Mac: the
> sample case reads its documents at once and a new case in the sample brings them in, a search that finds nothing says so,
> the sample says why a document cannot be added to it, and the export window closes with Esc and shows one Done.

## Subscription disclosure (App Review 3.1.2) — what the in-app paywall and the description must both state

The paywall (`Kalsmritikosh/UI/PurchaseGate.swift`) shows StoreKit's own localized prices; the copy below is the reference text.

- **Title and period of each plan:** Workbench monthly / yearly; AI Included monthly / yearly; AI Pro monthly / yearly; Highest
  Precision monthly / yearly.
- **Price per period (US):** Workbench $4.99 / month, $39.99 / year; AI Included $39 / month, $389.99 / year; AI Pro $99 / month,
  $989.99 / year; Highest Precision $249 / month, $2,489.99 / year; packs $9.99 / $34.99. **India** (set in App Store Connect;
  Apple's storefront prices include GST): Workbench ₹249 / ₹1,999; AI Included ₹3,499 / ₹34,999; AI Pro ₹8,999 / ₹89,999;
  Highest Precision ₹22,999 / ₹2,29,999; packs ₹899 (500) / ₹2,999 (2,000). The monthly AI
  prices assume Apple's rounded US points $39.00 / $99.00 exist (owner check, `release/IAP_SETUP.md` §6).
- **What each includes:** Workbench — the whole investigation workflow, every optional tool and all personas, no AI of ours, Online AI with your own Anthropic key (billed by
  Anthropic). AI Included — Workbench + 2,000 AI credits a month. AI Pro — Workbench + 6,000 AI credits a month (AI Pro yearly: 5,400 a month) + larger
  whole-case reads (up to 3,000 credits per confirmed read vs 600). AI Included yearly gets the same 2,000 credits every month.
  Highest Precision — AI Pro's tools + 15,000 AI credits a month (yearly: 13,500 a month), every answer read a second time
  independently with an AI decision where the two readings differ, every page also read as an image; whole-case reads up to
  6,000 credits; more checks, not certainty.
- **Free trial:** Workbench only, 14 days, for eligible new subscribers; then the chosen Workbench price. The AI plans have none.
- **Credits:** 1 credit = US$0.01 of Claude cost at Anthropic's published rates; each request is charged its actual cost rounded
  up (at least 1), a failed request costs nothing; the estimate is shown before a whole-case read; one request ≤ 400 credits; a
  daily limit applies (1,500 AI Included / 4,000 AI Pro / 10,000 Highest Precision). Monthly credits reset on the purchase day and do not carry over.
- **Credit packs:** 500 credits $9.99, 2,000 credits $34.99, consumable, **never expire**; with an AI plan used after the month's
  credits; **without a subscription (pay as you go, 2026-11-15)** they pay for Online AI only (no monthly allowance; 400 credits a
  request, 600 a confirmed whole-case read, a daily limit); a refunded pack's remaining credits are removed.
- **Auto-renewal and cancellation:** renews automatically unless cancelled at least 24 hours before the period ends; manage or
  cancel in the Apple Account (System Settings ▸ your name ▸ Media & Purchases ▸ Subscriptions, or App Store ▸ your name ▸
  Subscriptions). Moving up takes effect at once; moving down at the next renewal. 3-day billing grace.
- **Links shown on the paywall:** Terms of Use (EULA) and Privacy Policy; Restore purchases; Manage subscription.

## Screenshots (captured 2026-12-25 on the candidate's code)

Captured by the agent from the running app on the throwaway acceptance case (supplier invoice INV-2041, fictional; launch
`--ui-test --acceptance-case`, Private mode, a fictional investigator name — never the person's saved preferences), window
1280 × 800 pt, then set on the app's blue (#3B6BE6) with a caption at 2880 × 1800. Delivered outside the repository in
`~/Downloads/InvestigationsMadeEasy-AppStore/macOS-2880x1800/` (captioned) and `…/plain/` (the screen alone). Captions say only
what the screen shows (no "AI", no "guaranteed", no "no account"). The earlier shot list below is kept for reference.

### Earlier shot list (2026-11-04, kept)

Use `Resources/Fixtures/ProjectDelta` (synthetic) or the public-domain packs in `KalsmritikoshTests/Fixtures/InvestigationCases`.

1. **Home / "What are you investigating?"** — the first-run question that opens a persona with a case ready.
2. **Case file** — the case's documents with custody hashes and the chronology.
3. **Ask in a case with AI** — an answer whose every statement links to its source line (quality strip visible).
4. **The once-per-case permission sheet** — "Let the AI read this case?" with the documents sent / not sent and the estimate.
5. **Contradictions & gaps** — two sources that disagree, both cited.
6. **Findings report** — sections with claims, every sentence linked to its source.
7. **Plans** — the plan picker's three choices: 1. Workbench, 2. Pay as you go (the two packs with Buy buttons), 3. AI Included / AI Pro; prices and the trial line.
8. **Offline search results** — Ask with AI off: matching passages with the question's words in bold and "Open source".

Optional: Settings ▸ Online with the credit meter; "What was sent" log.

## App Review notes (paste into App Review Information ▸ Notes)

> Investigations Made Easy is investigation documentation software for adults (18+). It keeps every source of an
> investigation with custody, builds the chronology, finds contradictions and gaps, and produces a report where every
> sentence points at its source. Judgement stays human: the app never decides guilt, privilege, credibility or root cause.
> No account or sign-in. The main app has no network entitlement; the knowledge base is encrypted at rest.
>
> 0. FIRST LAUNCH: the app first shows "Before you start" — the key points of the Terms of Use, with links to the Terms and
>    the Privacy Policy. Tick "I have read and agree to the Terms of Use and the Privacy Policy" and choose "Agree and
>    continue" ("Quit" closes the app). It is asked again only when the Terms change.
>
>    After the agreement the welcome screen opens.
>
> 1. QUICK LOOK WITHOUT AI (no purchase needed for the sample): on the welcome screen choose "Try a sample case" (later:
>    Help ▸ Replay the Tutorial, or the plans screen's "Try a sample case"). The sample library opens with its tutorial and
>    eight fictional documents (a contract, Amendment 7, invoices and supplier emails). Ask a question (e.g. "When was
>    Amendment 7 approved?" or "Was invoice 432 paid?"). With AI off the answer is "Search results for …": matching
>    passages, words in bold, "Open source" opens the cited document. "Back to my archive" leaves the sample.
>
> 2. SUBSCRIBE (Sandbox account): the paywall shows Workbench (14-day free trial), AI Included, AI Pro and Highest
>    Precision, monthly and yearly, the two credit packs, at storefront prices, with Restore purchases, Manage subscription, Terms and Privacy links.
>
> 3. AI INCLUDED (the publisher pays): buy AI Included monthly with the Sandbox account. Right after the purchase the app
>    shows "Turn on AI for your AI plan" with the AI's terms and where documents go (Anthropic, through the publisher's
>    relay). Choose "Allow AI to read case documents you permit". This one step turns on Online mode, "Use AI to write
>    answers" and AI reading of case documents, and records the terms acceptance — no other setting is needed. (If you
>    chose "Not now": Ask shows search results that name the missing step, with a "Turn on AI…" button; or Settings ▸
>    Online ▸ "Turn on AI…".) Settings ▸ Online ▸ "Check credits" shows 2,000 credits.
>    Requests go to the publisher's relay (Cloudflare Worker, kals-ai-relay.kalsmritikosh-ai-relay.workers.dev), which verifies the subscription with the App
>    Store Server API (Sandbox transactions are accepted), reserves the request's worst-case cost in credits, forwards to
>    Anthropic (Claude Opus 5.5) under the publisher's own key, and charges the actual
>    cost. Recordings are transcribed on the Mac (Apple's on-device speech recognition) and are not sent. The relay stores counts and credits only, never content. Your review usage runs on the publisher's key under a
>    hard monthly safety cap set in the relay (US$100 during review); plans stop being sold before it is reached, and if it
>    were reached, the app says the service is paused until the 1st.
>
> 4. THE PERMISSION SHEET (Guideline 5.1.2(i)): open a case (the sample case or a new case with a few documents) and Ask
>    a question. The first AI use in that case shows "Let the AI read this case?": exactly which documents go to Anthropic,
>    which do not and why (e.g. privileged), size, and the estimate in credits. "Allow for this case" sends; "Not now" sends
>    nothing and returns search results. You are asked again only if the case's documents change. The answer's statements
>    are each checked against the source line they cite; everything sent is listed in Settings ▸ Online ▸ What was sent.
>
> 5. CREDIT PACKS / PAY AS YOU GO: the plan picker's "2. Pay as you go" or Settings ▸ Online ▸ "Buy 500 credits" (consumable,
>    never expires). No subscription is needed: without one, the credits pay for AI questions only (adding documents needs
>    Workbench). With an AI plan they are spent after the month's credits. Restore purchases on another Mac brings the balance back.
>
> 6. OWN KEY (Workbench): with Workbench, Settings ▸ Online ▸ "Claude (Anthropic)" — the only own-key provider — paste an
>    Anthropic API key (Keychain) and choose "Save key"; the same one-step sheet appears ("Allow AI to read case documents
>    you permit").
>    The same permission sheet appears, with the estimate in dollars; requests go directly from the Mac to api.anthropic.com.
>    We do not provide a key for this path.
>
> Network access is confined to the bundled, sandboxed extension KalsmritikoshNetworkHelper: HTTPS POST only to
> api.anthropic.com (own key) and the relay (AI plans), with GET to those two only for the status and results of a batched
> read; HTTPS GET only to five public-record sources (data-api.ecb.europa.eu, sanctionslistservice.ofac.treas.gov,
> scsanctions.un.org, api.gleif.org, www.courtlistener.com) or a page the user asks to capture; and, only if the user turns
> on trusted timestamps (off by default, Settings ▸ Privacy), a POST of at most 256 bytes — a SHA-256 hash and a random
> number — to the time-stamping server the user names. Online AI is switched off for App Store accounts in CN, HK, MO, RU, BY, VE, AF, MM, YE, IR, KP, SY, CU, and only
> Workbench is sold there (no AI plan, no credit pack, no own-key setup).
> Minimum macOS 15.6. Contact: Shrabani Sasmal, sasmalgiri@gmail.com.

_The relay host above is the one deployed on 2026-12-04 (`relay/README.md` step 6). If the relay is not running at submission,
do NOT attach the AI plans or packs to the submission and delete steps 3–5 (Guideline 2.1: IAPs must be testable)._

## Do-NOT-claim checklist (verified against this copy, 2026-11-04)

- [x] No accuracy percentages, no "solves cases", no "proves", "finds the truth", "determines guilt"; the investigator decides (2.3.1).
- [x] Says the app is an investigation aid and AI output can be wrong; not legal, financial or professional advice.
- [x] "Every AI statement is checked against the exact source line it cites" — registered (`asc.ai-checked`, CLAIMS_APP.md);
      it says checked, not "correct".
- [x] Does not claim every format, legal admissibility, video understanding, a scale number, or a bundled reasoning model.
- [x] Does not imply AI by default; English only stated (owner 2026-12-22: this release ships English only), and the reading limits (Hindi and Arabic speech, Bengali/Tamil PDFs, handwriting) are stated (release list A8).
- [x] Does not claim "no network" falsely: default on-device; Online mode, AI plans and own keys are opt-in with a permission sheet.
- [x] No zero-data-collection claim; the privacy label declares the AI sends and the relay's counts.
- [x] States each plan's price, period, content, credits, that packs never expire (3.1.1), that only Workbench has a trial, and
      auto-renew/cancel terms (3.1.2); no free AI anywhere.

# The iPhone and iPad platform of the same record (`ecosanskritiinnovation.Kalsmritikosh`, version 3.1)

_Added 2026-12-28 by the agent (owner decision 2026-12-26, "make both same"): the Mac app itself now runs on iPhone and iPad.
In App Store Connect: the app's record ▸ add the iOS platform ▸ version 3.1; universal purchase (the same subscriptions and
packs). Each platform has its own description, promotional text, keywords, What's New, screenshots and review notes — the
Mac text above stays the macOS platform's. Written from the app's own screens on the iPhone and iPad simulators.
Agent-prepared, not counsel-reviewed._

## Metadata (iOS platform)

| Field | Value |
|---|---|
| Name | **Investigations Made Easy** — the record's name (one app on all devices) |
| Subtitle (≤30) | `Private case files, cited` (25) — as the Mac |
| Category / age rating / seller / support / price | As the Mac app (18+; free download; the same subscription group and packs) |
| Devices / requirement | iPhone and iPad; iOS and iPadOS 18.0 or later; Online AI needs iOS/iPadOS 26 or later |
| Export compliance | `ITSAppUsesNonExemptEncryption = NO` (Apple OS crypto only) |
| App Privacy | The record's one label — the same answers as the Mac (`release/APP_PRIVACY_LABEL.md`): the AI sends of a case the person allows, the relay's counts |
| Availability | As the Mac app, with the same 13 storefronts where only Workbench is sold |

**Keywords (≤100 chars):** `investigation,case,evidence,scan,interview,exhibit,chronology,custody,hr,fraud,compliance,report` (96)

## Promotional text (≤170 chars, iOS)

> Run an investigation from intake to findings on your iPhone or iPad — the same app as on the Mac. Ask AI about a case and every statement is checked against its source.

## Description (iOS)

> Investigation documentation made easy — on iPhone, iPad and Mac.
>
> Investigations Made Easy is a private, on-device case file for investigators in HR, compliance, fraud, insurance, law, journalism and research. It is the same app on iPhone, iPad and Mac; one subscription covers all of them.
>
> Run the whole case — intake, plan, evidence and exhibits, interviews, evidence for and against each allegation, your finding and closure — in one case log.
>
> Add documents from Files or scan them with the camera. The app builds a structured record — people, dates, events, facts — and answers your questions citing the exact source passages; when no passage supports an answer, it says so.
>
> Ask AI about a case — with your permission, once per case. With an AI plan or your own Anthropic key, Claude reads a whole case; first the app lists which documents would go to Anthropic (privileged material never does) and the cost. Every AI statement is checked against the exact source line it cites; what cannot be matched is left out.
>
> Private by design. The knowledge base is encrypted on the device. No account, no sign-in, no analytics. With AI, only the documents of a case you allow go to Anthropic; without AI, nothing leaves the device. Exports (PDF, Word, CSV, each with a signed receipt) are saved where the Files app shows them.
>
> • Built for AI. Without AI it still takes documents in, searches them and makes cited reports, but does not read what they mean.
> • Documents, email, chat exports, scans and recordings
> • Search and ask across everything — answers come with citations
> • Timelines, contradictions and gaps between documents
>
> Plans: the same as on the Mac — Workbench, AI Included, AI Pro and Highest Precision, monthly or yearly, and credit packs; your storefront's price is shown in the app. Payment is charged to your Apple Account. Subscriptions renew automatically unless cancelled at least 24 hours before the period ends; manage or cancel in your Apple Account settings.
>
> On the Mac only: AppleScript and Services, the Share and Safari extensions, reading Messages and browser history from the Mac's Library.
>
> English only in this version.
>
> An investigation aid for adults (18+). It organises and cites your evidence; it does not decide findings, guilt or outcomes — you do. AI output can be incomplete or wrong; verify against the cited originals. Not legal, financial or professional advice.
>
> Terms of Use: https://sasmalgiri.github.io/kalsmritikosh/terms.html · Privacy: https://sasmalgiri.github.io/kalsmritikosh/privacy.html

## What's New (iOS, version 3.1)

> Investigations Made Easy now runs on iPhone and iPad — the same cases, the same plans as on the Mac.

## Screenshots (iOS)

iPhone 6.9" 1320 × 2868 and iPad 13" 2752 × 2064, from the simulators with the built-in fictional sample only (never the
person's saved preferences). Delivered outside the repository in `~/Downloads/InvestigationsMadeEasy-AppStore/` (the folders
named `universal-…`); the 2026-12-25 iPhone and iPad shots show the retired Field app and are not used.

## App Review notes (iOS)

> Investigations Made Easy is investigation documentation software for adults (18+), the same app as the approved Mac app,
> now on iPhone and iPad. No account or sign-in; the knowledge base is encrypted on the device.
>
> 0. FIRST LAUNCH: "Before you start" — tick "I have read and agree to the Terms of Use and the Privacy Policy" and choose
>    "Agree and continue".
> 1. SAMPLE (no purchase needed): after the agreement, on the welcome screen choose "Try a sample case" (later: Guide ▸
>    "Replay the tutorial (sample case)", or the plans screen's "Try a sample case"). Search for "Amendment 7", or Ask a question (e.g.
>    "Was invoice 432 paid?"): with AI off the answer is "Search results for …" with the matching passages. "Back to my
>    archive" leaves the sample.
> 2. EXPORT: Outputs ▸ "Export timeline, people or documents…" ▸ Check ▸ Export…: the file and its receipt appear in the
>    Files app under On My iPhone (or iPad) ▸ Investigations Made Easy ▸ Exports.
> 3. SUBSCRIBE (Sandbox account): the same subscription group and packs as the Mac app (universal purchase); steps 2–6 of
>    the Mac notes apply unchanged.
> 4. NETWORK: on iPhone and iPad the app itself makes the approved requests (no helper extension): HTTPS only, to
>    api.anthropic.com (own key) and the publisher's relay (AI plans), the five public-record sources, and — only if
>    the user turns them on — the time-stamping server the user names; every send is shown and recorded first, as on the Mac.
>    Online AI needs iOS/iPadOS 26 or later.
>
> Contact: Shrabani Sasmal, sasmalgiri@gmail.com.

# NOT SUBMITTED (owner 2026-12-26): the separate iPhone and iPad app — kept for reference (`ecosanskritiinnovation.KalsmritikoshViewer`)

_Added 2026-12-25 by the agent from the app's own words (Start screen, Capture, the case screen), its permission texts
(`project.pbxproj`) and `release/APP_PRIVACY_LABEL.md` (iPhone and iPad section). Owner decisions 2026-12-25: the App Store name
**Investigations Made Easy Field** (the name under the icon stays "Investigations Made Easy"; "Investigations Made Easy" is the
Mac record's) and age rating **18+**. Agent-prepared, not counsel-reviewed._

## Metadata

| Field | Value |
|---|---|
| Name (≤30) | **Investigations Made Easy Field** (30) — owner decision 2026-12-25 |
| Subtitle (≤30) | `Scan, capture and quote cases` (29) |
| Primary / secondary category | Productivity / Business |
| Age rating | **18+** (owner decision 2026-12-25, matching the Mac app, the Terms and the first-launch agreement). Questionnaire: answer honestly (no web view, no user-to-user content, no AI); then set the age to 18+. |
| Seller / copyright | `© 2026 Shrabani Sasmal` |
| Support email | sasmalgiri@gmail.com |
| Price | Free; no in-app purchases (the app has no StoreKit code) |
| Devices / requirement | iPhone and iPad; iOS and iPadOS 18.0 or later |
| Export compliance | `ITSAppUsesNonExemptEncryption = NO` in the build (as the Mac app) |
| App Privacy | **Data Not Collected** — "No, we do not collect data from this app" (`release/APP_PRIVACY_LABEL.md`, iPhone and iPad section) |
| Availability | All storefronts (no AI, nothing to restrict) |

**Keywords (≤100 chars):** `investigation,case,evidence,scan,interview,chronology,custody,exhibit,field,companion,quote,report` (98)

URLs: the same Privacy Policy (its section "Cases on the iPhone and iPad"), Support and Marketing URLs as the Mac app; the Terms
of Use link ends the description.

## Promotional text (≤170 chars)

> Start a case on your iPhone or iPad: scan documents, take photos, record agreed interviews and quote passages with their source. Works with the Mac app, or on its own.

## Description (2,171 characters of 4,000)

> Investigation documentation made easy — on your iPhone and iPad.
>
> Investigations Made Easy Field is the iPhone and iPad app of Investigations Made Easy. It works with the Mac app, and also on its own.
>
> On its own: start a case under Cases and add evidence under Capture — scan a document, add from Files, take a photo or video, or record an interview the person has agreed to. What you add is kept on this device, encrypted, exactly as received; copies made from it (a PDF of a scan) are kept apart.
>
> Work the case from a question: write your finding and link it to the exact passages for and against, keep a chronology with dates, amounts and references, note contradictions and enquiries, track requests for evidence, and list the people involved. Search the case's documents and quote a passage word for word, with the document and the place it came from.
>
> With your Mac: read your archive, scan, write notes, tag, file and quote, and open signed snapshots. Your notes, tags and scans travel through a sync folder you choose (for example iCloud Drive), encrypted with your own sync passphrase. To give someone one case, export a signed snapshot on the Mac; they open it under Snapshot and compare your key fingerprint.
>
> What needs your Mac: asking questions of your archive's documents and reading new files into it happen in the Mac app.
>
> Try it first: a fictional sample archive is built in, so you can search and quote before adding anything of your own.
>
> • No AI on the iPhone and iPad: page text and interview transcripts are made on this device.
> • Camera and microphone are used only when you scan, photograph or record, and only with your permission.
> • Unlock with Face ID.
> • Nothing you add is sent to us or to any AI service; files leave the device only when you share them or through the sync folder you choose.
>
> English only in this version.
>
> An investigation aid for adults (18+). It organises and cites your evidence; it does not decide findings, guilt or outcomes — you do. Not legal, financial or professional advice.
>
> Terms of Use: https://sasmalgiri.github.io/kalsmritikosh/terms.html · Privacy: https://sasmalgiri.github.io/kalsmritikosh/privacy.html

## What's New (version 3.0)

> First release: cases on the iPhone and iPad — capture, chronology, findings linked to passages — and the companion to the Mac app.

## Screenshots (captured 2026-12-25 from the simulator, fictional sample data only)

iPhone 6.9" 1320 × 2868 (iPhone 17 Pro Max simulator) and iPad 13" 2752 × 2064 landscape (iPad Pro 13-inch simulator), the app's
built-in fictional sample archive and a case "Harbour Lane invoice (sample)" with the collector "Sample Investigator"; status bar
9:41. Delivered outside the repository in `~/Downloads/InvestigationsMadeEasy-AppStore/`.

## App Review notes

> Investigations Made Easy Field is the iPhone and iPad app of Investigations Made Easy (Mac). It has no AI, no network code, no
> account and no purchases; nothing is collected.
>
> 0. FIRST LAUNCH: "Before you start" shows the key points of the Terms of Use with links to the Terms and the Privacy Policy.
>    Tick "I have read and agree to the Terms of Use and the Privacy Policy" and choose "Agree and continue".
> 1. SAMPLE: Start ▸ "Open the sample archive (fictional)". Search for 4,860.00, choose an occurrence: it becomes a quote with its
>    document and place.
> 2. A CASE WITHOUT A MAC: Cases ▸ enter a name for case records ▸ + (New case): a question, a short title and a country. Open the
>    case: Chronology (add an entry), Findings, Contradictions and enquiries, Requests, People.
> 3. CAPTURE: Capture ▸ choose the case under "Into" ▸ Scan a document / Add from Files / Take a photo or video / Record an
>    interview. Camera and microphone are asked for only then; transcripts are made on the device.
> 4. WITH A MAC (optional, not needed for review): Your archive ▸ Choose sync folder… pairs with the Mac app through a folder
>    the person chooses, encrypted with their passphrase.
>
> Contact: Shrabani Sasmal, sasmalgiri@gmail.com.
