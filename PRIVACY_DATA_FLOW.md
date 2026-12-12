# Privacy data flow — superseded (2026-12-02)

This file described an early design ("no cloud path in release") that no longer matches the app. It is kept only so old links
resolve. The current, authoritative descriptions are:

- **Public privacy policy:** `docs/privacy.html` (every destination, what is sent, when, and under whose terms).
- **App Store privacy label:** `release/APP_PRIVACY_LABEL.md` (Apple's data types, collected / linked / tracking).
- **Privacy manifest:** `Kalsmritikosh/PrivacyInfo.xcprivacy`.

In short, for the record: in Private mode (the default) nothing leaves the Mac. With Online mode on, the app's sandboxed network
helper can reach only Anthropic (Claude) — directly with the person's own key, or through the publisher's relay on Cloudflare on
an AI plan — and the public lookups the person
starts (ECB exchange rates, OFAC and UN sanctions list downloads, GLEIF, CourtListener, a web page they capture, a time-stamping
server they name). Each send is shown first, allowed by the person (once per case for a case's documents, page images and the
second AI check), and recorded on the Mac. Recordings are transcribed on the Mac by Apple's on-device speech recognition and are not
sent (owner decision 2026-12-07: online transcription is not offered). There is no analytics, telemetry, advertising or account service.
