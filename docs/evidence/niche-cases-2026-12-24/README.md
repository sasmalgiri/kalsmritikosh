# Niche cases — 24 live cases (cyber crime, financial, unusual), 2026-12-23/24

Owner 2026-12-23: "do the test with more different cases like cyber crime cases, take more niche unique cases and test it as
much possible". Same method as `docs/evidence/subject-cases-2026-12-22/` (fictional cases written before the run with eight
questions and keys kept outside the repository; 11 files each of every type incl. audio and video; worked through the Mac
app live on the evaluation key, profession chosen per case, every machine reading approved as read; agent grading).
Build: with the counts/products recommendation (c2fb3f10), attachment names (93a0c418) and the Debug-only held-conclusion
log (so every hold could be read).

## Result — about 170 of 184 (92 %), no answer stated a wrong fact

| Case | Profession | Score |
|---|---|---|
| SIM-swap crypto theft | Investigator | 6.5 |
| Business e-mail compromise | Forensic accountant | 8 |
| Deepfake CEO voice | Compliance | 8 |
| Sextortion of a teenager | Investigator | 8 |
| Crypto rug pull | Journalist | 7.5 |
| Engineer exfiltrating code | Lawyer | 7.5 |
| Ransomware claim, negotiated payment | Insurance investigator | 8 |
| Dark-web forged-documents shop | Researcher | 6.5 |
| Fake carbon credits | Journalist | 7 |
| Olive oil cut with seed oil | Compliance | 8 |
| Carer draining a father's savings | Own matter | 7.5 |
| Diploma mill | Researcher | 7.5 |
| Counterfeit cancer medicine | Investigator | 6.5 |
| Ponzi scheme in a cooperative | Forensic accountant | 8 |
| Export-control breach | Lawyer | 8 |
| Fishing vessel scuttled | Insurance investigator | 6.5 |
| Pangolin scales in timber | Investigator | 8 |
| Looted antiquities | Researcher | 7.5 |
| Doping in a cycling team | Journalist | 8 |
| School bursar and sports fund | Compliance | 7.5 |
| Patent troll, backdated notebooks | Lawyer | 6 |
| Relative missing since 1987 | Genealogist | 6 |
| Fake-landlord rental scam | Own matter | 8 |
| Crop insurance vs weather data | Insurance investigator | 7 |

Re-checks on the same build (live): the cargo-theft value now answers from the app's exact multiplication ("USD
1,216,800.00 … from the app's exact multiplication"); the trade-secret "file he e-mailed home" now answers by the
attachment's name; the pharma "9 programs" count is shown; the ransomware case's BTC × rate came from the new multiply tool.
The evaluation key reached its account's (raised) spending limit during the last re-check (narcotics) — and the new
'usageLimit' message was confirmed live.

## Fixed after this run (85de4152)

IP addresses, the "'447 patent" short form and labelled lot numbers are labels, not numbers; a "+" in a file name; a page
range written as the same range ("p. 41-44"); new `average` and `divide` tools as the app's arithmetic. Probed and already
right: a time beside a date, a day range in a month. See `holds-and-slips.md`.

## Remaining losses

Speech in videos (misheard words — honest refusals), and conclusions that name a figure the AI did not quote (the rule
working). Files: `answers/<case>.md`, `answers/<case>-readings.txt`.
