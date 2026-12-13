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

## 3. Fixtures still to produce (not in this repository yet)

The instructions ask for a fictional **signed snapshot**, its **known test fingerprint**, a **separate reviewer
passphrase** (kept only in the App Review notes, never in the app or this repository's code) and a **disposable sync
folder** with expected results. They are not produced yet, for this precise reason:

- The Mac app signs snapshots and sync batches with the Mac's own device key (`ConformanceSigningKey`, in that Mac's
  keychain). Producing review fixtures with it would put the owner's real signing identity into public review material,
  and the agent may not use the owner's keychain.
- What is needed: a fixture generator that signs with a **disposable key made for the fixture** (the viewer accepts any
  valid signature and shows the sender as "unknown" until the fingerprint is compared, which is exactly what a reviewer
  should see), builds the snapshot from the bundled fictional sample, and writes a sync folder with two batches.
- The reviewer passphrase must be chosen by the owner at submission time and entered only in App Store Connect's review
  notes.

Expected results to give the reviewer once they exist: the snapshot opens after comparing the fingerprint and entering
the passphrase, and the viewer says which kind of package it opened; the sync folder opens with the passphrase and lists the two
fictional notes; a wrong passphrase says so and, after three tries, that a forgotten passphrase cannot be recovered.

## 4. Screenshots

Not recorded: this Mac has no iOS simulator runtime installed and no device is attached (see `docs/ios-release/STATUS.md`).
