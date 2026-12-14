> **SUPERSEDED (D-4, 2026-08-27)** — the canonical public text is
> `docs/privacy.html` / `docs/terms.html` / `docs/support.html`
> (matching `LegalNotice.termsVersion` 1.5, 2026-08-27). This draft is
> retained for history only; do not link or submit it.

# Investigations Made Easy — Privacy Policy

_Draft for the owner to review and host at the App Store "Privacy URL". Last reviewed 2026-07-22.
Copy is written to match the locked product contract in `SHIP_DECISIONS.md`; if any product
claim changes, update this document in the same change (GOV rule)._

## Summary (plain language)

Investigations Made Easy is a **local, on-device** knowledge workspace for your own documents and email.
**We do not collect, transmit, sell, or share any of your data.** Your files, the text extracted
from them, the questions you ask, and the answers you receive **never leave your Mac** in the
release build. There is **no account, no sign-in, no analytics, and no telemetry.**

## What data the app handles — and where it stays

| Data | Where it lives | Leaves your device? |
|---|---|---|
| Documents/email you point the app at | In place, plus the app's local database in your Mac's Application Support container | **No** |
| Extracted text, entities, events, facts, embeddings | Local SQLite database on your Mac | **No** |
| Your questions and the generated answers | Computed on-device; stored locally in your history | **No** |
| Optional "managed evidence vault" copies | A local, content-addressed folder on your Mac (only if you turn it on) | **No** |
| Crash logs / diagnostics | Only what **you** choose to export and send; nothing is sent automatically | **Only if you export & send** |

## No network in the release build

The shipping app contains **no network provider**. Cloud reasoning/OCR code paths exist only in
internal developer builds and are compiled out or made unreachable for release by the app's
`PrivacyGate`. Reasoning uses **Apple's on-device Foundation Models** where available; where they
are unavailable the app runs in a fully deterministic, no-model mode. The text-embedding model
(BGE-small) is **bundled** and runs on-device. There is no background uploader and no model
downloader in v1.

## Data collection (App Store "nutrition label")

**Data Not Collected.** The app collects no data. It requires no account and performs no tracking.
The only files it reads are the ones you explicitly select, under macOS's standard security-scoped
permission prompts, which you can revoke at any time in System Settings.

## Your control

- **Access:** all your data is in local files you own; you can inspect or copy the database directly.
- **Deletion:** removing a folder from the app, or deleting the app's Application Support container,
  removes the corresponding data. Redaction and "forget" actions are explicit and audited in-app.
- **Portability:** answers and work products export to standard files you keep.

## The iPhone and iPad app

The iPhone and iPad app (bundle `ecosanskritiinnovation.KalsmritikoshViewer`) is a companion to the Mac app. It contains
**no network code**: it sends nothing to us or to anyone else, and it has no account, analytics or advertising.
It works with three things, kept apart on the device:

| What | How it travels | Who can read it |
|---|---|---|
| **Your archive (personal sync)** | Encrypted, signed files in a sync folder you choose (iCloud Drive, Dropbox or another Files location). The service holding that folder moves the files between your devices under its own terms; this app does not choose or contact it. | You, with your sync passphrase |
| **A signed snapshot of your own library** | A read-only folder you export on the Mac and carry yourself (AirDrop, Files, a disk) | You, with the snapshot passphrase |
| **A case package for someone else** | One case's reviewed, permitted documents, encrypted and signed, handed over by you | The named recipient, with the passphrase you give them. This is a disclosure: their copy cannot be withdrawn. |

On the phone:

- **Drafts.** Scans and notes are kept on the device, protected while it is locked and excluded from device backups,
  until the sync folder holds them; they are then removed. Unsaved work is kept separately for each archive.
- **Previews.** Temporary files, removed when the preview closes, when you leave the app and at the next launch.
- **Keys.** The sync key is kept in this device's keychain, available only on this device.
- **Lock.** With "Lock when I leave the app" on (the default), the archive and snapshots need Face ID, Touch ID, the
  device passcode or your sync passphrase. The Start tab, help and the fictional sample do not.
- **Disconnect** removes the sync key and the folder link; your archive stays in the folder and on your Mac. Unsaved work
  stays on the phone for that archive unless you choose to discard it.
- **Deleting the app** removes its drafts and previews; choose Disconnect first to remove the sync key from the keychain.
- **Lost passphrase.** A sync or snapshot passphrase cannot be recovered by anyone, including us.
- **Older snapshots.** Snapshots made before package format 2 open with a warning: their original files and names were not encrypted.

### Cases on the iPhone and iPad (standalone)

The phone and iPad can also hold cases of their own (Cases, Capture, Review and Reports tabs) — no Mac, account or sync
service, and still no network code.

| What | Where it is kept | Leaves the device? |
|---|---|---|
| Cases, records, decisions, roles and their history | An encrypted database inside the app's storage, protected while the device is locked; the key is in this device's keychain, this device only | Only in a package, backup or report **you** make and carry |
| Scans, photos, videos (camera), interview recordings (microphone, with the person's agreement), files added from Files | Encrypted originals beside the database, kept exactly as received; no location recorded | Same |
| Page text and interview transcripts | Made on the device (Apple Vision; Apple speech recognition set to on-device only) and kept beside the original | Same; nothing is sent for recognition |
| Reports (PDF) | Made, read back and kept on the device with a receipt (digest) | When you share them (share sheet, Files, AirDrop, mail) — a disclosure that cannot be withdrawn |
| Case packages and signed receipts | Encrypted, signed folders sent to your own devices or to a colleague who holds a role in the case, with a passphrase you choose (never stored) | Carried by you; all-or-nothing on arrival; a copy cannot be recalled |
| Device name and key fingerprint | Each device's signing key stays inside its encrypted cases; the name is the one you choose | Shown to the devices you send packages to |
| Backup of every case, recovery kit | Encrypted with passphrases you choose, written where you choose | Carried by you; neither passphrase can be recovered by anyone |

- **Roles** decide what each named person may do in a case; they are not separate accounts or sign-ins. Restricted
  records are seen only by people with work or review rights and never go into a report. Health papers and family papers
  marked sensitive are always restricted; a health paper goes into a shared copy only if the person chooses to include it
  and the recipient is one they allowed.
- **Key change** ("Change the key…") encrypts every case again; an earlier recovery kit stops working and must be made again.
- **A lost or replaced device** can be taken off the list: its later packages are refused here (and on the person's other
  devices once they receive a package from this one). What is already on that device cannot be erased from here.
- **Deleting the app** removes the cases stored in it; packages, backups, kits and shared reports stay where they were put.
- **Permissions:** camera, microphone, speech recognition and Face ID, each asked on first use. No location, contacts or
  photo-library access.

## Children

The app is not directed at children and collects no personal data from anyone.

## Changes

Material changes to this policy will be published here and reflected in the app's version notes.

## Contact

_Owner to insert a public support/privacy contact address before submission (see `SUPPORT.md`)._
