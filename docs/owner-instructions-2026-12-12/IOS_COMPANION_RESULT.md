# iOS companion gaps C01–C12 — result (2026-12-13)

This answers `Kalsmritikosh_iOS_Gap_Analysis_2026-12-13.md` §02 (C01–C12) and §06 A. The standalone iPhone work (S1–S7, §03–05, Appendix A) is out of scope here.

## Commits

| Commit | What |
|---|---|
| `28c864d0` | C01–C11: shared logic in SyncCore, the Mac export side, the viewer screens, strings and tests |
| `c5199581` | C12 (agent parts): app icon from the existing artwork; a Release build for a generic iOS device in CI |
| this document | the result |

## Where the code is

- **`SyncCore/CompanionWork.swift`** — drafts, save results, preview files, search pages and outcomes, quote anchors, operation states, the query sequencer and the text index.
- **`SyncCore/CompanionPackage.swift`** — package format 2, chunked file encryption, the sender fingerprint, and sender recognition.
- **SyncCore additions:**
  - `SyncAck`, written by the Mac (`SyncEngine.writeAck`) and read by `SyncStore.acks()`
  - `SyncBatch.operations`
  - note versions and conflicts in `SyncReplay`
  - `SyncCrypto.derivedKey`
- **Mac side:**
  - `Kalsmritikosh/App/CompanionPackageExport.swift`
  - `Kalsmritikosh/UI/CompanionExportSheet.swift`
  - `LedgerCipher.createKeyed`
  - Settings ▸ Your data ▸ Export signed snapshot… now opens the export sheet first.
- **Viewer:**
  - `SnapshotLedger` and `SnapshotVerifier` (both also compiled into the test target)
  - `SyncLibrary` and `SyncLibraryView`
  - `ContentView`
  - new: `ViewerShell` (Start tab, privacy cover, re-lock), `ViewerSample` with `SampleArchive.json`, `ViewerText` with `Viewer.xcstrings`

## Item by item

**C01 — keep work after a failed save.**
- Every write returns an explicit result:
  - `written` — the folder holds it, as batch *n*
  - `keptOnDevice` — not in the folder, with the cause
  - `unchanged`
- The causes are told apart: disk full, folder unavailable, unreadable, not open, other. Each has its own next step and a Retry button.
- **Notes:**
  - The editor keeps a protected draft as you type. Drafts are written atomically with complete file protection and are excluded from backup.
  - Save closes the editor only when the note was written. Otherwise the text stays on screen with the cause and Retry.
  - A note whose text cannot be read is not opened for editing. It says so and offers Retry.
- **Scans:**
  - The pages are stored on the device the moment the camera hands them over, before the camera closes. The PDF is then made and saved.
  - Pages left by an interruption are recovered in order at the next launch.
  - A camera failure is reported. Before, the camera just closed.
- "Unsaved work on this device" lists every draft with Retry and Discard (Discard asks first). A draft that cannot be read is listed and never deleted.
- Disconnect warns when drafts would be lost.
- **Not tested on a device:** a real full disk, losing folder access mid-write, or a forced quit during a three-page scan. The logic is tested with fixtures.

**C02 — protect snapshot originals.** Snapshots now use package format 2.
- Originals are off by default in the export sheet.
- When included, each original is encrypted:
  - with a key derived from the snapshot passphrase (PBKDF2, then HKDF with its own purpose label)
  - in 1 MB AES-GCM chunks, each bound to the file, its position and whether it is the last
  - under a random file name
- The original file names exist only in a sealed map. There is no readable `kalsnapshot-sources.json`.
- A test checks that no file in a real exported package is named after a document or contains its text.
- The viewer decrypts an original only into a preview file.
- Snapshots made by earlier versions still open, with a warning that their originals and names are not encrypted.
- The tests cover:
  - a wrong passphrase
  - a changed, dropped or reordered chunk
  - a file cut short
  - a changed byte in the signed manifest

**C03 — limit what travels.**
- The export sheet makes you choose between:
  - **One case, for someone:** pick the case, name the recipient, tick the permission box, and see what goes and what is left out, with the reason for each.
  - **My whole library, for my own devices:** an explicit choice, with a warning.
- A case package's ledger is a new database. It holds only:
  - the case's in-scope current documents, less privileged, coded-privileged and restricted-or-unlabelled ones
  - their file names (no paths)
  - their passages and the search index
- No other case, entity, summary, history or report exists in it.
- The viewer says which kind of package it opened.
- Test: case B's package holds only its own document. Case A's privileged document and the other case are absent from the list, the text, the originals and the database tables.
- **Not done:** the export is listed with the Mac's backups (`recordBackup`), but it is not written to the case's own log.

**C04 — private, correct previews.**
- Each preview gets its own folder, named with a UUID and the source digest, with complete protection.
- The URL is returned only after the file has been read back and checked against the source digest.
- The file is removed when the preview closes, when the document view goes away, on disconnect, on Close Snapshot, when the app goes to the background, and at launch.
- The privacy cover is a window above every sheet and Quick Look, so the app-switcher snapshot shows no content.
- With "Lock when I leave the app" on (the default), coming back requires Face ID, Touch ID or the passcode.
- The two-claim.pdf case is tested.
- **Not done:** the app switcher, lock and relaunch were not walked on a device.

**C05 — unmistakable incomplete searches.**
- Lists and searches are paged in a stable order with totals and a "Show more (x of y)" button.
- Every SQL error throws, so a failed search is never shown as an empty list.
- Outcomes are told apart: zero (only when everything was searched), results, partial, failed (the earlier results are kept and marked as earlier) and unavailable.
- Each answer has a coverage line: how many documents were searched, how many have no text, and when the snapshot was made.
- In the sync tab, search reports the documents whose text was not searched (originals on the Mac, files still being read).
- Tested with 5,001 documents and 201 matching passages, to the last result, plus a query that fails.

**C06 — typed text stays a note.**
- "Select a passage to quote…" finds the exact words in this version of the document. When they occur more than once, you choose which occurrence you mean.
- A quote is saved with the source's SHA-256, its page, its occurrence and its offset. These travel as extra annotation fields, which the Mac ignores and every phone reads.
- Typed text is saved as a note on the document, with no quote.
- Each highlight shows its standing:
  - quoted from this version
  - your note, not a quote
  - the document has changed since this was selected
  - these words are no longer at the selected place
  - selected on your Mac
- Tested: an invented quote, a repeated sentence and a changed source.

**C07 — signer recognition.**
- The Mac writes a signed `kalsnapshot-sender.json`: this Mac's name and the full fingerprint of its signing key. The export summary shows the fingerprint, to be passed on separately.
- Before asking for the passphrase, the viewer checks the sender:
  - **Recognised** — by the full fingerprint only.
  - **Unknown** — explains that the signature is valid but the sender is not known.
  - **Changed** — the package names a sender you know but carries a different key. It is never shown as that sender.
- The person can:
  - compare a fingerprint they type or paste
  - remember the key without comparing
  - open it once
  - choose Don't open (cancel), which opens nothing
- Two legitimate Macs of one sender can both be enrolled.

**C08 — sync progress and conflicts.**
- Every change has a durable operation id, carried in the batch. A retry reuses it.
- Each change shows one state:
  - saved on this device only
  - waiting for the folder
  - in the folder, not yet confirmed by your Mac
  - applied on your Mac
  - edited elsewhere at the same time
  - refused by your Mac
- "Applied" comes only from the Mac's acknowledgement (`acks/<Mac>.json`), which is sealed with the store key and signed by the Mac's registered key. A forged or changed acknowledgement is ignored.
- Competing edits of one note keep both versions. You choose "Keep this version" or "Keep both". A later edit made on top of one of the versions closes the conflict on every device.
- **Not done:** two devices offline, a delayed upload, a repeated batch and a removed device were not tried on real providers.

**C09 — responsive search.**
- Searches run off the main actor. A newer query, a closed snapshot or a changed archive drops older results.
- The text of the folder's files is read once per file revision, off the main actor, with progress shown and a Pause switch.
- Previews are made only when opened.
- **Not done:**
  - The index is kept in memory for the session; there is no index on disk.
  - The timings at 100, 1,000 and 5,000 items on the oldest supported iPhone have not been measured.

**C10 — first-time user.** A new **Start** tab has:
- **Try it first:** a bundled sample archive. It is fictional: invented invoices for a possible double payment, and a statement with a missing page. You can search it, choose an occurrence to quote, and remove it (Show it again brings it back).
- **Set up with your Mac:** a four-step checklist using the Mac's real menu paths.
- **What needs your Mac.**
- **If something goes wrong:** folder missing, no connection, wrong passphrase.

The archive tab also recognises each problem and says what to do next: the folder cannot be found, this is not a sync folder, files are not downloaded yet, wrong passphrase (and after three tries, that a forgotten passphrase cannot be recovered), or a newer format.

**C11 — language and accessibility.**
- Every word the viewer shows comes from `ViewerText` and `Viewer.xcstrings`:
  - 196 keys, generated by `l10n.py` from the code's literals
  - a core surface, so `check` fails on any missing translation
  - ten machine-drafted translations, marked `needs_review`. The translator flagged terms for review, for example "Snapshot", "passphrase", "privileged" and the menu paths in some languages.
- The Face ID purpose string is in all 11 languages.
- A test fails if a viewer screen passes an English literal straight to a label.
- Text uses text styles (Dynamic Type), icon-only controls have VoiceOver labels, and no action needs a drag.
- **Not done:** a walk in each of the 11 languages at the largest text size with VoiceOver on a small iPhone.

**C12 — agent parts.**
- **Icon:** the existing Mac artwork (`icon_1024.png`) is opaque and full-bleed, so it was assigned to the iOS slot. No art was made. Empty dark, tinted and Mac slots were removed.
- **Links:** the privacy policy and support links are in the Start tab (`HelpLinks` URLs).
- **CI:** a Release build for a generic iOS device, checking the bundle's icon, languages, sample and Face ID purpose.
- **Export compliance:** reassessed below; the declaration is not changed.

## `ITSAppUsesNonExemptEncryption` — reassessed, not changed

**What the viewer does with encryption:**
- SQLCipher 4.19.0: AES-256 pages, with the key derived from a passphrase.
- CryptoKit: AES-GCM sealing; Ed25519 and P-256 signatures; HKDF.
- CommonCrypto: PBKDF2.

**What implements it:**
- The SQLCipher binary links Apple's CommonCrypto (`CCCryptor*`, `CCHmac*`, `CCKeyDerivationPBKDF`) and bundles no OpenSSL. This was checked with `nm` on the iOS slice.
- No proprietary or non-standard algorithm is used.

**What it is for:**
- protecting the person's own data on the device
- authenticating batches, acknowledgements and packages
- since C02/C03, protecting a package the person gives to a named recipient

**The open question:**
- The first two uses fit the data-at-rest and authentication exclusions the declaration rests on (`docs/DISTRIBUTION_PACK.md` §5; L-5 in `docs/legal/LEGAL_PRIVACY_DECISION_SHEET.md`).
- Giving an encrypted case package to another person is closer to protecting data in transit to a third party. That may fall outside those exclusions and into the mass-market route, which may need an annual self-classification report.

**Decision:**
- The declaration stays `NO`, consistent with the Mac app and with L-5's standing condition: "only if counsel agrees".
- L-5 should now name the case package explicitly when counsel answers Apple's questionnaire.
- If counsel puts it under mass market, set the value to `YES` in both targets and file what Apple's questionnaire asks for.

## Tests

**`IOSCompanionTests`** — 11 tests, all pass:
- drafts
- previews
- paging and outcomes
- quotes
- senders
- acknowledgements and conflicts
- sequencer
- package crypto
- case package
- sample and strings

**`CompanionViewerRoundTripTests`** — updated for format 2; 3 tests, all pass.

**Touching suites** — 73 tests, all pass:
- SyncCore, SyncEngine and SyncReplay
- SmartMapS18
- LedgerExport and BackupReservedName
- Annotations
- LocalizationCatalogue and LocalizationConcept
- SEC07ErasureReach
- SmartMapS9 (including `everyEntryPointIsGuarded`)
- DeepDiveBatch2

**Builds:**
- Viewer, Debug, iOS Simulator: succeeded.
- Viewer, Release, generic iOS device: succeeded.
- No warnings in the viewer or SyncCore files.
- Mac `buildForTesting`: succeeded.

**Other checks:**
- `l10n.py sources`, `merge` and `check`: 0 problems.
- `ci/guards/run-all.sh`: clean.
- Model-name grep: 25, unchanged.

**Why there is no iOS unit-test target.** Adding one means new targets and a scheme in the project, plus a simulator test run in CI, which costs Actions minutes. Instead, the logic sits where the Mac test target already compiles it:
- SyncCore
- the viewer's non-UI files (the test target has always compiled the viewer folder except its screens)

The SwiftUI and UIKit screens are compile-checked by the two viewer builds only.

## Still open

These need a person, a device or the owner:

1. **Physical-device runs (§06).**
   - On a small iPhone at iOS 18, a current iPhone, an iPad, and a Mac with a phone: cold start, the largest text with VoiceOver, a denied camera, low storage, a forced quit during a scan, a lock and background with app-switcher snapshots, and offline search.
   - With iCloud Drive and one third-party Files provider: a delayed upload, a repeated batch, simultaneous edits, and a renamed or revoked folder.
   - Timings at 100, 1,000 and 5,000 items.
2. **An iOS UI-test suite**, and a simulator test run in CI (not added: no iOS test target, Actions budget).
3. **The signed archive, validation, TestFlight install, and App Review notes.** App Review needs a fictional signed sample snapshot, its passphrase and a test sync folder. These need the owner's signing identity and App Store Connect access.
4. **Export compliance (L-5)**, now including the case package: counsel's answer; the declaration changes only on that answer.
5. **Native review of the 196 viewer strings and the 21 new CaseContext/InfoPlist strings** in ten languages.
6. **A case-log entry for an issued case package.** The recipient and the documents are not yet written to the case's own log; the export is listed only with the Mac's backups.
7. **Dark and tinted icon variants**, if the owner wants dedicated artwork. Today iOS derives them from the default icon.
