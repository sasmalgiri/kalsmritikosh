# Niche run — held conclusions and misses (Debug log text)
- s41 q6: 41200000 LUMA not in checked quotes (in an unquoted part) — rule working
- s40 (q5/q?): USD 2,940 from the briefing named in the conclusion — rule working
- s42 q6: "between 10 and 14 October" — date range vs ISO log dates? PROBE
- s42 q6 (look): reference "hal.zip" from file "calib+hal.zip" — '+' splits a file name: BUG to fix
- s37 q4: number 1; q5: 120575.8 (sum not via app tool?); q6: date — no log yet (before the debug build)
- s44 q4: IP 198.51.100.90 read as the number 198.51 — BUG (IPv4 must be an identifier)
- s44 q6: 7.42 XMR — check if unquoted
- s44 q2: video answer unconfirmed (6 statements did not match) — likely misheard speech; check readings
- s52 q3: 'the number 52' — time 05:52 vs log written 0552? PROBE time formats

## Matching slips to fix after the run (probe each, then fix with tests)
A. IPv4 address read as a decimal number ("198.51" from 198.51.100.90) — s44
B. legal short form "the '447 patent" read as the number 447 — s57
C. hyphenated lot number "Lot 18-0442" yields the number 18 — s57
D. "pages 41-44" vs the note's "p. 41-44" (p./pp./page/pages, "41 to 44") — s57
E. file name with '+' ("calib+hal.zip") split into a reference "hal.zip" — s42
F. "05:52" beside "17/11/2024" — time with a date (probe) — s52
G. "between 10 and 14 October" vs ISO dates (probe) — s42
H. a dotted date '30.10.1987' read as the decimal 30.1 — s58
I. no average/division tool: '10-year average yield 180.2 bu/acre' declined — s60 (add an app 'average'/'divide' tool)
