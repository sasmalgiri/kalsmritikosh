# iPhone and iPad app — release summary

Fill one copy of this summary per candidate build. This copy describes the current state of `investigations-next`.
It is not a candidate: no signed archive, upload or device run exists yet.

## Identity

| Field | Value now | Where it comes from |
|---|---|---|
| Commit | the commit that adds this file (the work on `investigations-next` after `0a74564b`) | `git rev-parse HEAD` at archive time |
| Marketing version | 1.0 | `MARKETING_VERSION`, target KalsmritikoshViewer |
| Build number | 1 | `CURRENT_PROJECT_VERSION`. Must be raised and unique for every upload |
| Bundle identifier | `ecosanskritiinnovation.KalsmritikoshViewer` (kept) | `PRODUCT_BUNDLE_IDENTIFIER` |
| Deployment target | iOS and iPadOS 18.0 | `IPHONEOS_DEPLOYMENT_TARGET` |
| Device families | iPhone, iPad | `TARGETED_DEVICE_FAMILY = 1,2` |
| SDK / Xcode | built locally with Xcode 27.0 (27A266a), iOS SDK 27.0 | `xcodebuild -version` |
| Encryption declaration | `ITSAppUsesNonExemptEncryption = NO`, pending counsel (L-5, now naming case packages) | `docs/owner-instructions-2026-12-12/IOS_COMPANION_RESULT.md` |

## Changes since the C01–C12 companion (`3ee3b43d`)

- P0-01: a scan is complete only when every camera page is stored once with its digest; partial scans say which page needs attention and are never published.
- P0-02: unsaved work, operation logs and late writes belong to the archive (store ID) they were made in.
- P0-03: the archive and snapshots stay locked unless authentication succeeds (or the archive's own passphrase is entered); every window is covered when the app leaves.
- P0-04: Keep both reads both versions first and writes one batch naming what it resolves; replay and the Mac close a conflict only on that.
- C03: a case package is bound to the approved review and each original's approved digest, and every package is a recorded disclosure in the case history (prepared → exported or failed → sent → received; reconciled once after a crash).
- Standalone S1/S2 (first slice): an encrypted case store on the phone; Cases, Capture and Review tabs; camera and microphone purposes; reviewer fixture generator.
- iOS unit and UI test targets; an iOS CI job; a bundle check.
- Public privacy and support wording for the phone.

## Known limits

- No iOS test has run on a simulator or device yet (no simulator runtime on the development Mac; the CI job is new).
- Reviewer fixtures are generated at submission by the owner (`scripts/ios-review/make-reviewer-fixtures.sh`); none exist yet.
- The privacy and support pages do not yet describe the standalone cases, camera photo/video or the microphone.
- No physical-device run D01–D08. C09 timings not measured. Native review of the ten translations not done.
- Standalone: S1 and S2 at unit level (Mac host); S3–S7 not started; 2 of 168 jobs partial, none accepted.

## Tested devices

None.

## Compatibility and rollback

- Readers: the previous viewer build reads package formats 1 and 2 and sync format as before. Batches now may carry
  `resolves` on note file ops; older readers ignore the field. An older viewer's "Keep this version" (an edit on top of
  one version, without `resolves`) no longer closes a conflict on newer devices — it stays open until resolved again;
  nothing is lost.
- Drafts: drafts kept by the previous build have no archive; the new build lists them for a confirmed recovery into an
  archive and never deletes them. A rollback to the previous build would show drafts made by the new build only if they
  sit in the old folder — they do not (they live under `CompanionDrafts/archives/<store ID>/`), so a rollback hides but
  does not destroy them. Do not ship a rollback that removes that folder.
- Stopping a rollout: in App Store Connect, pause phased release or remove the build from sale; ship a corrective build
  with a higher build number. Never ship a build that rewrites or deletes new-format records.
