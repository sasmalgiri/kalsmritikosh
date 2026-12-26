# L9 on-device transcription — measured (2026-12-07)

Love programme L9: "Recordings are transcribed well on the Mac, without Google."

## How it was measured

`KalsmritikoshTests/TranscriptionQualityTests.swift` (switched on only for a measured run; committed off; never on hosted CI).
An interview-like script (names, dates, an amount, an invoice number) was spoken into audio files by four of the Mac's own
voices (US, UK, Indian and Australian English), then transcribed on this Mac by the app's own transcriber — Apple's on-device
speech recognition through `PiecedTranscriber` (recordings over 7 minutes are cut into overlapping 5-minute pieces). Nothing
was sent anywhere. Word error rate (WER) = substitutions + deletions + insertions over the script's words.

## Result

| Recording | Length | WER (raw) |
|---|---|---|
| en-US voice (Samantha) | 29 s | 29.9 % |
| en-GB voice (Daniel) | 30 s | 35.1 % |
| en-IN voice (Rishi) | 34 s | 26.8 % |
| en-AU voice (Karen) | 29 s | 34.0 % |
| en-US, long (two 5-minute pieces) | 8 min 47 s | 30.7 % — transcribed in 39 s |
| **Mean of the four voices** | | **31.2 %** |

**Most of the raw WER is how numbers are written, not mishearing:** "the fourth of March" comes back as "4 March", "one
thousand dollars" as "$1000", "twenty twenty six" as "20 2 6". Read as an investigator would:

- **Right in every voice:** every date (4, 9 and 12 March), the amount ($1000 / 1 000), the invoice number (7 7), "accounts
  payable manager", "Harbour Supplies", what happened (paid twice, noticed, asked the bank to recall it).
- **Wrong:** unusual surnames — "Okafor" became "oka for", "Walker" or "Opar" in all four voices; "Asha Rao" became "Vara" in two
  of four; "Northside Roofing" was lost once ("Rupin").
- **Long recordings:** the pieced path loses nothing — the 8 m 47 s recording scores the same as the short ones.

## The newer recogniser, measured and adopted (same day)

The same recordings through Apple's newer on-device recogniser (SpeechAnalyzer with its transcriber module, macOS 26):

| Recording | Older recogniser | Newer recogniser (as the app now uses it) |
|---|---|---|
| en-US (Samantha) | 29.9 % | 22.7 % |
| en-GB (Daniel) | 35.1 % | 24.7 % |
| en-IN (Rishi) | 26.8 % | 16.5 % |
| en-AU (Karen) | 34.0 % | 25.8 % |
| en-US long, 8 m 47 s, two pieces | 30.7 % in 39 s | **23.4 % in 6 s** |
| **Mean of the four voices** | **31.4 %** | **22.4 %** |

It writes dates and numbers the way documents do ("the 4th of March 2026", "77", "$1000") and heard "Daniel Okafor" correctly
with the US voice; uncommon surnames are still its weak point ("Asha Rao" → "Asharal"/"Asharow" with three voices).
**The app now uses it first on macOS 26** (`SpeechTranscriber.analyzerSegments`, one timecoded line per result with the
recogniser's own confidence); the older recogniser stays for earlier macOS and whenever the newer one cannot run.

## The real error rate, and teaching it the case's names (owner question, same day)

The raw WER counts "4th" against "fourth", "$1000" against "one thousand dollars" and "77" against "seven seven" as errors.
Scored against the interview **as documents write it** ("the 4th of March 2026", "$1000", "77"; apostrophes, UK/US spelling
and thousands separators normalised — `normalizedWords`), the app's transcriber is:

| Voice | Raw WER | **Real (fair) WER** | Names right (of Asha Rao, Daniel Okafor, Northside Roofing, Harbour Supplies) |
|---|---|---|---|
| en-US | 22.7 % | **6.5 %** | 3 / 4 |
| en-GB | 24.7 % | **8.7 %** | 2 / 4 |
| en-IN | 16.5 % | **2.2 %** | 2 / 4 |
| en-AU | 25.8 % | **9.8 %** | 2 / 4 |
| Mean | 22.4 % | **6.8 %** | |

What remains is almost all **names**. The app now gives the recogniser the names the ledger already knows (the cases' people
first, then the most-mentioned people and organisations — `SpeechVocabulary`, on this Mac only). Measured:

- With the transcriber the app uses, the name list **changed nothing** (identical transcripts) — Apple documents name lists
  for its *dictation* recogniser.
- Apple's dictation recogniser **does** use them: **all four names right in every voice** (from 2–3 of 4) — but it is worse on
  everything else (fair WER 11–17 %: it drops words and punctuation and writes "4 March" for "the 4th of March").

So the app keeps the more accurate transcriber (6.8 %), with the name list wired in for when Apple honours it there. Combining
the two (the transcriber's text, the dictation recogniser's names) is the next experiment — it needs care not to change words
that were heard right.

## Verdict and next step

With the newer recogniser: good for dates, amounts, numbers and what was said; names are better but still the weak point.
The app says a transcript is the Mac's reading, shows it with timecodes and lets the investigator correct it and name the
speakers. Synthetic voices are clean audio; real phone and room recordings will score worse — the pilot's (L5) recordings are
the real test.
