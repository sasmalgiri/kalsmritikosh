# CLAIMS_APP.md — the claims registry's second and third renderings (RC-7 / P5-U1)

ONE claims discipline, three surfaces. The SITE surface lives in CLAIMS.md
(the audited `data-claim` id gate). This file registers the same discipline
for the other two renderings:

- **In-app claim strings** — load-bearing sentences the app itself shows.
- **App Store description sentences** — what the listing promises.

Rule: every row's verbatim fragment must occur in its named source file.
`ci/guards/app-claims-coverage.sh` verifies on every push; a fragment that
drifts (reworded, deleted) FAILS CI until the row is updated in the same
change — copy and registry move together or not at all.

## In-app claim strings

| Claim ID | Verbatim fragment in the app | Source |
|---|---|---|
| app.unreadable-honest | `recorded honestly — never faked` | Kalsmritikosh/UI/GuideContent.swift |
| app.ocr-incomplete | `extraction may be incomplete` | Kalsmritikosh/UI/CompletenessView.swift |
| app.evidence-only-state | `still answers every question from your evidence` | Kalsmritikosh/UI/OnboardingView.swift |
| app.private-mode | `Fully private (no AI)` | Kalsmritikosh/UI/SettingsView.swift |
| app.twin-badge | `Independent AI reading agreed.` | Kalsmritikosh/Brain/ComposeTwin.swift |
| app.q0-refusal | `Investigations Made Easy answers only from your ingested documents` | Kalsmritikosh/Brain/QuestionShapeRouter.swift |
| app.gk-banner | `Not from your documents — general knowledge from the on-device AI` | Kalsmritikosh/Brain/GeneralKnowledgeLane.swift |
| app.alcoa-wording | `Built on ALCOA++ principles, with Secure and Reliable.` | Kalsmritikosh/Investigate/CaseFile/CaseIntegrityReport.swift |
| app.alcoa-not-compliance | `it is not a validation, an e-signature or a statement of compliance` | Kalsmritikosh/Investigate/CaseFile/CaseIntegrityReport.swift |
| app.archival-pdf | `PDF/A-2b conformance is not verified by the app` | Kalsmritikosh/Export/ArchivalPDF.swift |
| app.certified-copy | `this is not an e-signature` | Kalsmritikosh/Export/CertifiedCopy.swift |
| app.encrypted-zip | `macOS Archive Utility (double-click in Finder) does not open AES ZIPs` | Kalsmritikosh/Export/EncryptedZIP.swift |
| app.retention-no-auto-delete | `The app never deletes on its own` | Kalsmritikosh/UI/RetentionSettingsSection.swift |

## App Store description sentences

| Claim ID | Verbatim fragment in the listing | Source |
|---|---|---|
| asc.private-on-device | `private, on-device case file` | release/APP_STORE_LISTING.md |
| asc.honest-refusal | `when no passage supports an answer, it says so` | release/APP_STORE_LISTING.md |
| asc.cited-answers | `answers come with clickable citations` | release/APP_STORE_LISTING.md |
| asc.on-device-ai | `and macOS 26 or later` | release/APP_STORE_LISTING.md |
| asc.evidence-only-default | `one setting ("Allow AI to read case documents you permit")` | release/APP_STORE_LISTING.md |
| asc.judgement-human | `It organises, finds and documents` | release/APP_STORE_LISTING.md |
| asc.no-decision | `It organises and cites your evidence` | release/APP_STORE_LISTING.md |
| asc.english-only | `English only in this version;` | release/APP_STORE_LISTING.md |
| asc.reading-limits | `Known limits: Hindi speech is written in Latin letters;` | release/APP_STORE_LISTING.md |
| asc.trial-then-buy | `try every Workbench feature free for 14 days (no AI credits), then the Workbench price` | release/APP_STORE_LISTING.md |
| asc.encrypted-at-rest | `the knowledge base is encrypted on` | release/APP_STORE_LISTING.md |
| asc.no-account | `No account, no sign-in, no analytics.` | release/APP_STORE_LISTING.md |
| asc.private-by-default | `without AI, nothing leaves your Mac` | release/APP_STORE_LISTING.md |
| asc.consent-before-send | `the documents of a case you allow go to Anthropic` | release/APP_STORE_LISTING.md |
| asc.ai-checked | `Every AI statement is checked against the exact source line it cites` | release/APP_STORE_LISTING.md |
| asc.case-permission | `with your permission, once per case` | release/APP_STORE_LISTING.md |

What each App Store row rests on (R-2, App Review 2.3.1, 2026-10-24). The ids are backticked so
`ci/guards/app-claims-coverage.sh` does not read these as fragment rows.

| Claim | Evidence |
|---|---|
| `asc.evidence-only-default` | `EvidenceOnlyRelease.enforced` = `!aiEnabled` with `aiEnabled` absent = off (Kalsmritikosh/Routing/EvidenceOnlyRelease.swift); toggle "Use AI to write answers" (Kalsmritikosh/UI/SettingsView.swift); SHIP_DECISIONS 2026-10-24 (1)–(2). No unit test pins the default (the test host keeps stored behaviour by design). |
| `asc.judgement-human` / `asc.no-decision` | SHIP_DECISIONS 2026-10-23 (4) and (6); the case report states "judgement stays with the investigator" (test:documentsAndLog in KalsmritikoshTests/CaseFileTests.swift). |
| `asc.english-only` | Owner 2026-12-22: this release ships English only — `InterfaceLanguage.otherLanguagesOn` / `ViewerText.otherLanguagesOn` = false force English on the Mac, iPhone and iPad and hide the chooser; the ten translations are kept, off (test:englishOnlyRelease in KalsmritikoshTests/InterfaceLanguageReleaseTests.swift). |
| `asc.reading-limits` | The limits measured in docs/evidence/format-coverage-2026-12-21/RESULTS.md (Hindi speech in Latin letters, no Arabic transcriber on that Mac, Bengali/Tamil broken layers flagged not re-read) and docs/RELEASE_LIST_2026-12-21.md A5 (handwriting read as print); the A3 rule and test:brokenTextLayer (KalsmritikoshTests/MachineReadingRiskTests.swift). |
| `asc.trial-then-buy` | Subscription group (owner decisions 2026-11-04: Workbench, AI Included, AI Pro) with Workbench `…edition.monthly` ($4.99, P1M) and `…edition.annual` ($39.99, P1Y), the only plans with a two-week free introductory offer (StoreKit/Kalsmritikosh.storekit); Kalsmritikosh/App/Store/Purchase.swift; test:trialThenPaidThenCancelled (KalsmritikoshTests/PurchaseTests.swift) |
| `asc.encrypted-at-rest` | test:aKeyedLedgerIsEncryptedOnDisk (KalsmritikoshTests/LedgerEncryptionTests.swift); SHIP_DECISIONS 2026-10-15 (W2-7). |
| `asc.no-account` | No sign-in or account exists in the app; the AI relay keys counts by the App Store transaction number only (relay/src/store.ts). The privacy label declares that identifier and the AI sends (release/APP_PRIVACY_LABEL.md, 2026-11-04) — the claim is about accounts and analytics, not about collecting nothing; site row `privacy.no-servers` in CLAIMS.md. |
| `asc.private-by-default` | grep:return .privateMode:Kalsmritikosh/App/Modules/ConnectivityMode.swift (site row `privacy.online-opt-in`); main app has no network entitlement (ci/guards/release-configuration.sh). |
| `asc.consent-before-send` | grep:OutboundConsentSheet:Kalsmritikosh (site row `privacy.consent-before-send`). |
| `asc.ai-checked` | test:unverifiedDroppedAndNotStated and test:wholeCaseOneCall (KalsmritikoshTests/CaseWholeReadingTests.swift) — a claim that does not verify is never shown; site row `answers.ai-checked`. Says *checked*, never *correct*. |
| `asc.case-permission` | test:consentOncePerDocumentSet (KalsmritikoshTests/CaseWholeReadingTests.swift); Kalsmritikosh/UI/CaseReadConsentSheet.swift; site row `privacy.case-permission`. |
