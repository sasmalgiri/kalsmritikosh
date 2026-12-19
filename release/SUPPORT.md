> **SUPERSEDED (D-4, 2026-08-27)** — the canonical public text is
> `docs/privacy.html` / `docs/terms.html` / `docs/support.html`
> (matching `LegalNotice.termsVersion` 1.5, 2026-08-27). This draft is
> retained for history only; do not link or submit it.

# Investigations Made Easy — Support

_Draft for the owner to host at the App Store "Support URL". Covers the §8 support-operations
checklist. Last reviewed 2026-07-22._

## Contact

_Owner to insert a public support email or page before submission._

## What Investigations Made Easy is

A private, on-device workspace that turns your own documents and email into a searchable,
evidence-cited knowledge base — fully on your Mac, with no account and no data leaving the device.

## FAQ

**Does my data go to the cloud?** No. The release build has no network provider; everything runs
on your Mac. See the Privacy Policy.

**Do I need an account or subscription?** No account, ever. Creating, editing and analysing need a
subscription — monthly or annual, the same access either way, bought through Apple; eligible new
subscribers get a 14-day free trial, after which the chosen plan renews automatically unless cancelled
at least a day before the period ends (Apple Account → Subscriptions). Permanent unlocks bought under
the earlier one-time offer stay valid. When no plan stands, your existing cases remain readable and
export, complete backup, recovery, Help, privacy and erasure controls keep working; nothing is deleted
because of billing. Optional Online AI uses your own provider account and may cost extra.

**Why does an answer say "not found in the documents searched"?** The App only answers from
evidence it can cite. If the fact isn't in your ingested files (or hasn't finished processing), it
tells you honestly instead of guessing.

**Why is a file listed as "couldn't be processed"?** Some formats are supported with limits, some
are preserved-only. Audio/video files are transcribed on your Mac while importing while *Transcribe audio & video* is on (Settings → Modules, the default); with it off they are catalogued and kept and can be transcribed later in the Transcripts screen, on-device (Apple Speech; English in this version). Convert can also transcribe as an explicit one-shot export. The Sources screen shows
exactly which files didn't make it and why. See the Supported Formats page.

**Why are answers deterministic-only on my Mac?** Rich AI answers use Apple's on-device Foundation
Models, available on macOS 26 hardware that supports Apple Intelligence. Where they're unavailable,
the App still works fully in deterministic mode (search, timelines, matrices, contradictions, gaps,
and cited reports).

**How big an archive can it handle?** The App is tested to the size stated on the store page. Very
large corpora may take longer to fully process; search becomes available before deep enrichment
finishes (the Sources screen shows both dimensions).

## The iPhone and iPad app

Requires iOS or iPadOS 18. With the Mac, the phone reads your archive, scans, notes, tags, files, quotes and opens signed
snapshots, offline. On its own it holds cases (below). Asking AI questions happens on the Mac only.

- **Try it first:** Start ▸ Open the sample archive (fictional). No Mac or folder needed.
- **Set up sync:** Mac: Settings ▸ Your data ▸ Sync through a folder (Settings ▸ Modules if it is not shown) ▸ choose a
  folder and a sync passphrase. Phone: Your archive ▸ Choose sync folder… ▸ the same folder ▸ the same passphrase.
- **Snapshot or case package:** Mac: Settings ▸ Your data ▸ Export signed snapshot… ▸ My whole library (your own
  devices) or One case (a named recipient, after reviewing what goes). Phone: Snapshot ▸ Open Snapshot; compare the
  fingerprint the sender gives you.
- **"2 of 3 pages saved. Page 2 needs attention."** The good pages are kept; Retry, or Scan page 2 again. A scan is
  saved only when every page is there.
- **"Unsaved work on this device"** is kept per archive (also after Disconnect) until the folder holds it.
- **"Two versions"** of a note: keep only one, or keep both as separate notes. Nothing is resolved while a version
  cannot be read.
- **Locked, no Face ID or passcode:** set a device passcode, or unlock with your sync passphrase. Nothing is deleted.
- **Forgotten passphrase:** cannot be recovered; set up the folder again on the Mac with a new one.

### Cases on the phone (standalone, no Mac needed)

- **Start:** Cases ▸ add your name ▸ New case (profession, country, who receives reports). Give others a role in the case
  under People and roles — roles are names on this device, not sign-ins.
- **Evidence:** Capture ▸ Scan a document / Take a photo or video / Record an interview (with the person's agreement) /
  Add from Files. Kept on the device, encrypted, as received; page text and transcripts are made on the device.
- **Camera or microphone does not start:** Settings ▸ Privacy & Security ▸ Camera / Microphone / Speech Recognition.
- **Professional work:** in a case, Professional work and Further professional work. "Source changed — look at it again"
  means a source was amended; an unfinished entry is kept and offered again.
- **Health papers:** always restricted; into a shared copy or binder only with "Include selected health papers on purpose"
  and an allowed recipient.
- **Reports:** Reports ▸ recipient ▸ Review ▸ Issue this version; the PDF is read back, then shared from there.
- **Another device or a colleague:** Devices and copies ▸ send a package (your passphrase) ▸ carry it ▸ Open a package… ▸
  bring the receipt back (Open a receipt…). Compare the fingerprints.
- **Backup, recovery kit, key change, lost device:** Devices and copies ▸ Backup, recovery and keys; Lost or replaced….
  After Change the key… make a new recovery kit. Passphrases cannot be recovered.

## Reporting a bug (privacy-safe)

1. In the App, reproduce the issue.
2. Export a diagnostic report from Settings (this contains app logs and counts — **review it and
   remove anything sensitive before sending**; it never includes your document contents by default).
3. Send it to the support contact with a short description and your macOS version.

The App never uploads diagnostics automatically — you choose what to share.

## Backup & restore

Your knowledge base lives in the App's Application Support container on your Mac. To back it up,
include your user Library in your normal Mac backup (e.g. Time Machine). To restore, restore that
container before launching. Re-ingesting your original folders also rebuilds the knowledge base
(processing is idempotent — unchanged files are skipped).

## Known limitations (v1)

- Audio/video: transcribed on this Mac while importing when *Transcribe audio & video* is on (the default; Apple Speech, English in this version); with it off, kept and transcribable later in Transcripts.
- Some legacy/office formats are extracted with disclosed limits; a few are preserved-only.
- Advertised scale is the **tested figure** on the store page — not an unlimited claim.
- Optional downloaded local models are **not** in v1.

## Release notes & rollback

Release notes ship with each version. If an update misbehaves, you can reinstall the prior version
from your purchase history; your local database is preserved across app reinstalls.
