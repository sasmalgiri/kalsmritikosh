# One universal app — Investigations Made Easy on iPhone, iPad and Mac

Owner decisions 2026-12-26 ("make both same"):

1. **The Mac app itself runs on iPhone and iPad.** It is one target, `Kalsmritikosh`, with the bundle
   `ecosanskritiinnovation.Kalsmritikosh`.
   - Same code, same features and same subscriptions (universal purchase).
   - One App Store record, "Investigations Made Easy", with an iOS platform added.
   - The separate iPhone/iPad app (`KalsmritikoshViewer`, "Investigations Made Easy Field") is not submitted. It stays in
     the repository as code to borrow from (its capture, scanning and touch 3D map).
2. **Mac 3.0 (build 2) ships now** from `investigations-next`. The iPhone/iPad version follows as an update of the same app.
   This work happens on branch `ios-universal` and joins the release only when verified.
3. **AI on iPhone/iPad goes direct, with the same rules.**
   - There is no helper extension on iOS, so the app calls the same two hosts (the publisher's relay and
     `api.anthropic.com`) directly.
   - The calls stay inside `Routing/Providers`, behind the same PrivacyGate, permission sheet and host allowlist.
   - The iOS privacy label declares the same AI data as the Mac.

## Starting point (measured 2026-12-26)

- **Build settings already allow iOS.** The target lists `SUPPORTED_PLATFORMS = iphoneos iphonesimulator macosx`, device
  family iPhone and iPad.
- **The first iOS simulator build** stopped on the app icon (no iOS size). It is fixed by adding the same 1024 px icon the
  iPhone app uses.
- **Mac-only code:**
  - 36 files `import AppKit` without a platform check.
  - `NSSavePanel` is used in 29 files, `NSPasteboard` in 24, `NSOpenPanel` in 19, `NSWorkspace` in 18, and
    `NSViewRepresentable` in 5.
  - There is one menu-bar extra, and AppleScript commands.
- **Entry point:** one `@main` (`KalsmritikoshApp.swift`) with an `NSApplicationDelegateAdaptor` and Mac menus. There is no
  iOS scene.
- **Network:** only through the Mac helper extension (`NetworkHelperClient`, ExtensionKit, macOS 26).
- **Platform-neutral:** Brain, Experts, Retrieval, Storage and Knowledge have no platform checks.

## Phases

| # | Phase | Done when |
|---|---|---|
| P1 | **Compiles for iOS.** Platform checks around AppKit. Small cross-platform helpers for the four Mac-only services: open a file or folder, save or export a file, copy to the clipboard, open a file or link. They use SwiftUI's `fileImporter`/`fileExporter`/`ShareLink` and UIKit on iOS, unchanged AppKit on the Mac. iOS entitlements per SDK (App Group id `group.…`). | The main target builds for the iOS simulator and for devices, and the Mac build and its tests are unchanged |
| P2 | **Runs on iPhone and iPad.** iOS scene and app delegate. The same `RootView` with the sidebar on iPad and tabs or a stack on iPhone. Menu commands reachable as toolbar items. The first-launch agreement. | The app launches on the simulator, agreement → sample case → Ask (search results) |
| P3 | **Reads documents on iOS.** Choose files or folders (Files and iCloud Drive) with saved access. Re-scan instead of folder watching. Camera scan and recordings borrowed from the iPhone app. | The acceptance case's documents are read on the simulator and cited in Ask |
| P4 | **AI on iOS.** A direct HTTPS path inside `Routing/Providers` to the relay and `api.anthropic.com` only (host allowlist), behind the PrivacyGate and the once-per-case permission sheet. | An AI answer through the relay on the simulator (sandbox plan), every claim checked as on the Mac |
| P5 | **Purchases on iOS.** The same StoreKit products in one subscription group; universal purchase (same bundle ID); restore on another device. | The plan journeys pass on iOS in StoreKit testing |
| P6 | **Every screen on iPhone and iPad.** Each Mac screen reachable and usable at phone and tablet sizes. Placeholders for Mac-only parts (AppleScript, Services, menu bar) clearly marked as Mac-only. | A GUI walk on iPhone and iPad simulators over the same steps as the Mac acceptance walk |
| P7 | **Release.** iOS tests in CI, screenshots, listing (one record, iOS platform), privacy label for iOS, the website's requirements, new candidate. | Release check on the new candidate; owner uploads |

Each phase is committed separately on `ios-universal`. The Mac's behaviour must not change: every Mac test batch and the
Mac acceptance walk are rerun before the branch joins a release.

## Open items found while porting (to close in P6 unless said otherwise)

- **Trusted timestamps:** on iOS the token's CMS signature is not checked, because iOS has no CMS decoder. The imprint and
  nonce still are. The iOS screen must say "signature not checked on this device", not "invalid".
- **AppleScript:** the commands are Mac-only (`ScriptCommands.swift`).
- **The device name in packages** is "iPhone or iPad" on iOS. iOS gives apps the person's device name only with an
  entitlement.
- **The offline attestation** (`NoNetworkAttestation`) applies to the Mac only. iOS has no API to read an app's own
  entitlements.
- **Relaunch after a language change, entering or leaving the sample, or a restore from backup:** on the Mac the app
  quits and reopens. iOS apps cannot relaunch themselves, so these need an iOS message ("close the app and open it
  again") and, for the restore, an iOS flow.
- **The quit guard for unsaved studio changes** is Mac-only. On iOS, pending case versions are written when the app
  resigns active or goes to the background (`PlatformLifecycle.saveMoments`). The studio's own writes must join that
  in P2.
- **The agreement's Quit button** is hidden on iOS (Apple's guidelines: no quit on iOS).
- **Open and save panels, alerts, "reveal in Finder" and opening files with another app** have iOS stand-ins that log
  `iOS-PORT` and do nothing (`Core/Platform/AppKitCompat_iOS.swift`). An alert stand-in never confirms anything. Each
  place gets its iOS document picker, share sheet or SwiftUI alert in P6. Find them with `grep -rn "runModal()"`.
- **⌘-click multi-select on the case map** (Arrange, Pin, Unpin): iOS has no global key state, so iOS needs a touch
  control for choosing several cards.

## P2 — first run on iPad (2026-12-26, iPad Pro 13-inch simulator)

**It runs.** The agreement, the welcome sheet, Home and the sidebar all appear, and the sample archive loads with its
banner and the 13-step tutorial. No crash. The run ended only when the interaction session was stopped from outside
(SIGTERM).

To fix next:

1. **Layout.**
   - The welcome sheet's buttons and bullets are cut off ("Try a sa…", lines ending in "…").
   - The profession grid sits in a very short scroll area.
   - The tutorial column pushes the sidebar off the left edge.
   - The Home work cards are cut off at the right.
   - The agreement's switch and "Agree and continue" are squeezed at the far right.
   - Remove the Mac minimum window size (`frame(minWidth: 1040, minHeight: 640)`) on iOS, and adapt the sidebar to
     iPad and iPhone.
2. **Mac wording on iOS:**
   - "on this Mac", "Recordings are transcribed on this Mac", "Help is one keystroke away (⌘?)", "this Mac's region
     setting", "Open Evidence ▸ Sources and add a folder".
   - The sidebar shows ⌘1…⌘9.
   - Use a device-neutral word ("this device"), or the platform's own word.
3. **Mac-only first-run page.** "What this Mac can do" (memory, the on-device model, Apple silicon) reads the host's
   memory and speaks of the Mac. On iOS it must describe the device, or be left out.
4. **Mac features offered on iOS:** the DEVONthink import and Spotlight options in "Your work". Hide them on iOS until
   they are ported.
5. **Embeddings on iOS.** The log shows "Embedding provider provider.local.coreml.embedder … failed (no usable vectors)".
   Check the bundled model on iOS, or vector search will be missing.
6. **A Picker with an empty selection** on the welcome sheet ("the selection "" is invalid").

- **Mac wording, plural strings.** These 5 strings have plural forms. The String Catalog cannot vary a plural fallback
  by device, so on iOS they still say "Mac" and need a code-side fix: the `%lld … this Mac` strings restored by the
  device-variation pass of 2026-12-26.

## P2 — first run on iPhone (2026-12-26, iPhone 18 Pro simulator), and what was fixed

Fixed (commit after aeca8e41):
- **Launch crash outside Xcode.** The library search path was the Mac form (`@executable_path/../Frameworks`), so
  SQLCipher was not found. iOS builds now add `@executable_path/Frameworks`.
- **Navigation on iPhone.** The collapsed split view showed only the sidebar. Choosing a screen now shows it
  (`preferredCompactColumn`), with the system's back button.
- **The sample on iOS.** The Mac relaunches to enter or leave the sample; iOS switches the library in place (shut down,
  a fresh app state, the launch sequence again).
- **Phone screen space.** The sample banner is one short line on a phone. The plans strip keeps to two lines in the
  small font. ⌘1–⌘9 hints are hidden in compact width.
- **The plans sheet:** the plan cards share the width on iOS. 104 more fixed Mac sheet sizes of 400 pt or more now
  adapt on iOS (`platformFrame(width:height:)`).
- **Going to the background** on iOS flushes pending studio writes.

Still open from this walk:
- The sidebar's floating "Ready" bar covers the rows on a phone.
- The plans sheet has no visible Close button on iPhone (swipe down works).
- Landscape on iPhone: to check on a device.

## P3 — reading documents on iOS (started 2026-12-26)

Fixed:
- **Folders inside the app's own storage** (the bundled sample, files copied in) were refused as "access denied". iOS
  answers "no" to scoped access for them, because none is needed. `BookmarkStore.resolve` on iOS now uses a folder
  that is readable.
- **The sample archive stayed empty — on the Mac too.** The background first read asked the import rule, and the
  sample refuses imports ("the sample case holds only its bundled documents"), so the sample's own bundled folder was
  never read. `SampleReading.mayAutoRead`: in the sample only its bundled folder is read; the person's folders stay
  refused. Tests: SampleReadingTests 3/3; SampleArchiveMode, Purchase, LovableProgram, SmartMapS18 and HelpRegistry
  71/71.
- **Embeddings in the iOS simulator** were all-zero vectors (Float16 output on the emulated GPU path). The simulator
  runs the model on the CPU; devices and the Mac use every compute unit.

Verified on the iPhone simulator: the bundled ProjectDelta folder is read ("Auto-reingest … kicking off bulk ingest" →
"pass complete" → 3 topics).

Done in P3 (2026-12-26):
- **Choosing documents.** The sidebar's Add Folder/Add Files, Evidence ▸ Sources and the first-run folder already use
  SwiftUI's `fileImporter`, which works on iOS (Files, iCloud Drive and other providers). The case's
  "Add documents…" now opens it on iOS too: files or folders, several at once, through the same add as the Mac.
- **Scan document.** On iPhone/iPad the case's actions add "Scan document": VisionKit's document camera. The pages
  become one PDF (all pages or nothing), then join the case through the same add. iOS camera permission text, iOS
  builds only.

Still to do in P3:
- Recordings (consented interviews) from the iPhone app's recorder.
- Files opened in or shared to the app from other apps.

## P4 — AI on iOS (2026-12-26)

- **The network.** `NetworkHelperClient.send` stays the one door on every platform: the allowlist and purpose checks
  (`checkDoor`), then the observation log. On the Mac it hands the request to the helper extension, as before. On iOS
  it hands it to `DirectNetworkCarrier` (Routing/Providers/Online), which applies the helper's own rules again:
  - HTTPS only.
  - POST only to the AI hosts, or a timestamp query of at most 256 bytes.
  - GET only to the public-record hosts, a batch's status, or a capture from the named host, with redirects held to it.
  - An ephemeral session and a 40 MB reply limit.
  - It keeps nothing and logs no content.
- **Online mode** is available on iOS 26 and later (`ConnectivityMode.onlineAvailableInThisBuild`), like the Mac's
  macOS 26 rule. The PrivacyGate, the permission sheets and the credit meter are the same code on both platforms.
- **Not yet verified live:** an AI answer on the simulator needs an AI plan in the sandbox or an Anthropic key. The eval
  key's spending limit returns on 2027-01-01. The privacy label for iOS changes from "Data Not Collected" to the Mac's
  AI data (P7).

Localization: `scripts/l10n/l10n.py merge` now applies the iPhone/iPad wording itself (`apply_device_variations`, main
app catalogues only; never the Viewer, where "your Mac" means the Mac), so a regenerated catalogue keeps it.
docs/localization/COVERAGE.md is refreshed; the guards pass.

## P6 — every screen on iPhone and iPad (started 2026-12-27)

- **Exports.** On iOS every "Export…/Save…" (39 save panels in 29 files) goes into the app's Exports folder, which the
  Files app shows under On My iPhone/iPad ▸ Investigations Made Easy ▸ Exports. A suggested name never overwrites (a
  number is added). The Mac's save panel is unchanged (`NSSavePanel.makeForSaving()`). iOS keys: UIFileSharingEnabled,
  LSSupportsOpeningDocumentsInPlace.
- **Ask on a phone.** Return sends (a multi-line field turns Return into a new line on iOS); a keyboard button in the
  composer puts the keyboard away (the keyboard bar's floating "Done" covered Send); a swipe down the answers dismisses it.
  While the keyboard is up on iPhone the sample banner, the header search and the plans strip step aside.
- **Area headers** (Evidence, Outputs, Search and the merged screens) wrap on iPhone/iPad (`AreaHeaderRow`, no sideways
  scroll view); section pickers are menus on iPhone (`areaSectionPickerStyle`). One row on the Mac as before.
- **Freeze in the sample library (2026-12-27).** Search, Evidence, Cases and Outputs froze on iPhone: the sample banner
  stacked above the collapsed split view made its push re-adjust insets without end. The banner and the plans strip are
  now insets inside each column (`SampleBannerInColumn`, `PurchaseStripInColumn`), each with one view identity (a branch
  around the content rebuilt the screen and Ask took the focus back).
- **Dead taps (2026-12-27).** `AuroraBackdrop`'s blobs spill far past the view they sit behind and took the taps of the
  header above (Outputs' "Export…", "Open Cases"): the backdrop never takes a tap now (all platforms) and is clipped on
  iOS; each area's screen is clipped on iOS (`areaContentClipped`: a scroll view's top edge effect drew over the header).
  The navigation title is inline on iOS.
- **Smaller fixes.** Cases header and Evidence ▸ Sources header in rows on iPhone; New case sheet fits; Workspaces and
  workflow templates put the list above the detail on iPhone (`PlatformPanes`); a search with no match says so (all
  platforms); result actions are 36 pt icons on iPhone (`phoneIconOnlyLabels`); the Sources folder row shows
  "…/parent/folder" on iOS; one Done in the Export sheet (all platforms: the Outputs wrapper added a second); a refused
  action in the sample shows its reason in an alert with "Back to my archive" (all platforms: it went only to the plans
  screen, so the paperclip seemed dead); the export receipt note says "when the system allows it" on iOS.
- **Verified on the iPhone 18 Pro simulator (2026-12-27):** no freeze; Back on every screen; Ask Return/keyboard button;
  Export ▸ Timeline CSV saved and listed in Files ▸ On My iPhone ▸ Investigations Made Easy ▸ Exports with its receipt;
  Open Cases; New case sheet; Tag and chronology sheets; sample refusal alert.

- **Mac panels and alerts on iOS (2026-12-27).** `NSOpenPanel.runModal()` shows the system document picker and
  `NSAlert.runModal()` the system alert, each waited for on the main run loop, so the 11 call sites compiled for iOS keep
  their Mac form. Verified: Templates ▸ Import… and Settings ▸ Import key (.p12)… (Files opens; Cancel and a wrong file
  handled).
- **Settings on iPhone.** Mac-only items hidden on iOS (iMessage and browser-history sources, the signed snapshot for
  the retired viewer, copying the library to another disk, the move-to-a-new-Mac guide); backup buttons stacked.
- **iPad walk (Walk iPad simulator, landscape and portrait, 2026-12-27):** every screen opens, no freeze; Search,
  Ask (Return, keyboard button), Export ▸ Files, New case, Workspaces side by side, Templates ▸ Import. The sample banner
  and plans strip are in the detail column only on iPad (in the 244 pt sidebar they took most of its height); Search's
  Find/Ask at its own width; Home's promises say "this device" (`PlatformWording`) and stack on iPhone.

Still open in P6:
- The Settings title shows twice on iOS (inline in the bar and as the screen's heading — iOS convention, kept).
- The sidebar's "Ready" card covers the last row until the sidebar is scrolled (iPhone; iPad landscape).
- Decorative images that VoiceOver reads by symbol name (sidebar, Home, Help, tutorial) — Mac too.
- Search snippets show raw Markdown (`**…**`) — Mac too. The first tap on the header search field sometimes misses.
- Workflow templates say "Choose a template on the left" (the list is above on iPhone); Go to shows Mac key hints.
