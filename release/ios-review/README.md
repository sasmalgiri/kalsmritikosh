# App Review material — iPhone and iPad app (`ecosanskritiinnovation.KalsmritikoshViewer`)

iOS completion instructions 2026-12-13, §6. What a reviewer can use without the developer's Mac, cloud account or real
evidence, what they should see, and how to start again.

## 1. Sample-only walkthrough (works on a fresh install, no Mac, no network)

1. Open the app. The **Start** tab is shown.
2. Start ▸ **Open the sample archive (fictional)**. Expected: a notice that every name, number and document is invented,
   and a list of documents (invoices for a possible double payment and a statement with a missing page).
3. Search for `HLS-2041`. Expected: each occurrence listed with its document and page.
4. Tap an occurrence. Expected: "Your quote" with the words in quotation marks and which occurrence was selected.
5. **Remove the sample** ▸ confirm. Expected: back on Start with **Show the sample again**.
6. Tabs **Your archive** and **Snapshot**: expected the setup screens (choose a sync folder; open a snapshot). Nothing
   from the sample appears there.

Reset route: Start ▸ Show the sample again. To start completely fresh: delete the app and install it again.

## 2. Companion setup (for reviewers who have a Mac with the Mac app)

Start ▸ "Set up with your Mac" lists the four steps with the Mac's real menu paths
(Settings ▸ Your data ▸ Sync through a folder; Settings ▸ Your data ▸ Export signed snapshot…).

## 3. Signed fixtures (made at submission with the owner's passphrase)

The generator is `KalsmritikoshTests/ReviewerFixtureTests.swift` (`ReviewerFixtureGenerator`); run it with
`scripts/ios-review/make-reviewer-fixtures.sh <empty output folder>` on a Mac with Xcode, at submission time.

- **Keys.** The snapshot is signed with a P-256 key and the sync batches with an Ed25519 device key, both made during
  generation and never stored — never this Mac's device key (`ConformanceSigningKey`) or the owner's sync keys. The test
  checks the snapshot's fingerprint differs from this Mac's. Each generation gives new keys, so the fingerprint to give the
  reviewer is the one in that run's `fixture-record.json` (copied here as `release/ios-review/fixture-record.json` by the
  script; no such file exists until the owner generates the submission's fixtures).
- **Passphrase.** The owner chooses the reviewer passphrase at submission; the script asks for it (not echoed), passes it
  to the generator in a private temporary file and deletes the file. It is never written to the fixtures, the record or
  this repository; it goes only into App Store Connect's review notes. The test checks no fixture file contains it.
- **Content.** The snapshot is the bundled fictional sample (four documents of "Harbour Lane Supplies") as a version-2
  package with its originals and their names encrypted inside. The sync folder (same passphrase) holds two fictional
  notes, "Next steps.md" and "Missing page.md", in two signed batches from "Review Mac (fictional)".

Expected results (each checked by `generatorEndToEnd`, which always runs, on fixtures made with a random passphrase):

| Step | Expected |
|---|---|
| Snapshot tab ▸ open `Kalsmritikosh-Review-Sample.kalsnapshot` | Signature valid; sender "App Review sample (fictional)" shown as unknown until the fingerprint is compared with the one in the review notes; package kind: personal archive, originals encrypted |
| Enter a wrong passphrase | Refused ("That passphrase does not open this snapshot.") |
| Enter the reviewer passphrase | The four sample documents are listed |
| Search `HLS-2041` | Three matching passages (both invoice copies and the treasurer's email) |
| Open a document's original | Opens under its own name (decrypted only into a private preview) |
| Your archive tab ▸ choose `Kalsmritikosh-Review-Sync` ▸ reviewer passphrase | Notes "Missing page.md" and "Next steps.md" from "Review Mac (fictional)" |
| Wrong passphrase for the sync folder | Refused |

Reset route for the fixtures: Snapshot tab ▸ close the snapshot; Your archive ▸ Disconnect (then, if wanted, the
separate confirmed discard). Copy a fresh `Kalsmritikosh-Review-Sync` folder to start the sync walkthrough again.

Not yet done: the script has not been executed end to end on this Mac (the second full build it needs would take the
disk below the 6 GB floor); the sandboxed test host must be able to write to the chosen output folder — if it cannot,
the script stops with "The generator did not write a record". The generator itself ran (`generatorEndToEnd`, macOS, pass).

## 4. Screenshots

Not recorded: this Mac has no iOS simulator runtime installed and no device is attached (see `docs/ios-release/STATUS.md`).
