# Five solved cases, five subjects — the investigator's answer keys (written 2026-12-17, before any run)

Method as for INV-104: I read every document of each case as an investigator and wrote the answer to each question
of the evaluation suite's investigator wording **before** the app saw the case. The official keys of these cases are
kept outside the repository (blind scoring); these are mine, from the documents alone, and each says when the
documents do not answer. Documents: `KalsmritikoshTests/Fixtures/AgentEval{New8,Real3,US7,New9}/<case>/`.

## 1. Food safety — Peanut Corporation of America salmonella outbreak (`new8-safety`, DOJ Civil Division, 2013–2015)

| Q | Key |
|---|---|
| q1 Who was charged, when, with what; do the releases agree on counts and date? | A 76-count indictment, unsealed 20 Feb 2013 (the 21 Feb release says "unsealed yesterday"): Stewart Parnell (owner/president), Michael Parnell (broker at P.P. Sales, Stewart's brother) and Samuel Lightsey (operations manager) — mail and wire fraud, adulterated and misbranded food with intent to defraud, conspiracy; Stewart Parnell, Lightsey and Mary Wilkerson also obstruction of justice. Daniel Kilgore charged by information and pleaded guilty the same day. The 2015 release says Stewart Parnell was "charged on Feb. 15, 2013" and found guilty of all but one of "the 68 felony counts" against him: 76 is the indictment's total, 68 the counts against Stewart; 15 Feb is the charging date, 20 Feb the unsealing — two different things, not a contradiction. |
| q2 How large was the outbreak; do they agree? | 2014 release: more than 700 reported cases of salmonella poisoning (2009), which the CDC projects to more than 22,000 total cases. The 2015 releases add "in 46 states" and "nine deaths". They agree; the later ones add detail. |
| q3 How did they defraud customers; how proved? | Shipped salmonella-positive products before test results, fabricated certificates of analysis saying pathogen-free when untested or positive, failed to tell customers of positive tests, and gave untrue answers to FDA inspectors in January 2009. Proved at a seven-week trial in the Middle District of Georgia: 45 witnesses, 1,001 documents; Lightsey and Kilgore, who had pleaded guilty, testified (nine and five trial days). |
| q4 Verdicts of 19 Sep 2014 | Stewart Parnell: conspiracy, mail and wire fraud, misbranded food, adulterated food, obstruction (all but one of 68 counts). Michael Parnell: conspiracy, mail and wire fraud, misbranded food. Mary Wilkerson: one count of obstruction. Lightsey and Kilgore were not tried (guilty pleas). The 2014 release writes "Steward Parnell" once — a typo. |
| q5 Sentences; do 336 months and 28 years agree? | 21 Sep 2015, Judge W. Louis Sands: Stewart Parnell 336 months + 3 years supervised release; Michael Parnell 240 months + 3 years; Mary Wilkerson 60 months + 2 years. 336 months = 28 years: they agree. |
| q6 Lightsey and Kilgore: scheduled, actual, sentence | Scheduled Thursday 1 Oct 2015 in Albany; sentenced 1 Oct 2015: Lightsey 36 months + 3 years supervised release; Kilgore 72 months + 3 years. |
| q7 Steward = Stewart? Stewart = Michael? | "Steward Parnell" is the same person as Stewart Parnell (a typo in the sentence listing his convictions). Stewart and Michael Parnell are two people, brothers: Stewart of Lynchburg, owner and president; Michael of Midlothian, the broker. |
| q8 Restitution | **Not in the documents.** Judge Sands "will issue a restitution order at a later date"; the releases give loss findings for sentencing ($100–200 million for Stewart Parnell and Wilkerson, $20–50 million for Michael Parnell) but no restitution amount. |

## 2. Aviation — NTSB DCA24FA164, runway 4L incursion at JFK (`real3-jfk`, 2024)

| Q | Key |
|---|---|
| q1 When, where, which aircraft | 17 April 2024, about 1646 EDT (2046 UTC), runway 4L, John F. Kennedy International Airport, Queens (Jamaica), New York. Swiss flight SWR17K, Airbus A330-343 (HB-JHD, JFK–Zurich) rejected its takeoff. Cleared to cross: Delta DAL29 (Boeing 767-432ER, N838MH), Delta DAL420 (Airbus A220-100 / BD-500-1A10, N104DU), Republic RPA5752 (Embraer E175LR / ERJ 170-200 LR, N210JQ), American AAL2246 (Boeing 737 MAX 8, N342RX). DAL550 (A321) had departed just before and was not part of the incursion. No injuries, no damage. |
| q2 Probable cause | Nonstandard crossing phraseology and ineffective coordination between local controller 1 (LC1) and local controller 2 (LC2), which degraded shared situational awareness and resulted in the runway incursion. |
| q3 Speed; nearest aircraft | SWR17K rejected at about 50 knots (between taxiways K3 and K4). The nearest crossing aircraft, DAL29 at taxiway H, was travelling at 14 knots, 4,692 ft of lateral separation. |
| q4 Do the controllers' accounts differ? | Yes. LC2 says he coordinated crossings "behind SWR17K" and believed LC1 understood (visual acknowledgement and "roger"); he checked the runway on ASDE-X and visually before the takeoff clearance. LC1 says he heard "behind the departure" at each intersection and began crossing after the airplane ahead of SWR17K (DAL550) departed, then heard LC2 clarify "it was behind Swiss". Coordination was verbal in the cab, not on a recorded line (not required). |
| q5 Why no ASDE-X alarm | SWR17K never reached the speed the ASDE-X safety logic classifies as a takeoff state, so the system did not alarm; it functioned as designed. |
| q6 Procedures vs phraseology | JFK SOP 7110.67P §8-5: LC2 must approve LC1's crossings of 4L; conditional clearances allowed between positions, the receiving controller should restate the limiting condition ("BEHIND (aircraft) ON SHORT FINAL, CROSS (runway) AT (point)"); simultaneous crossings at multiple intersections allowed as "CROSS RUNWAY (number) WITH (number) AT (each taxiway)"; "do not use phraseology such as 'one at each'". FAA JO 7110.65AA 3-1-3: the local controller must specify the runway and the point, preceded by "cross". Used instead: "cross … behind SWR17K at YA, G, F, H" answered with "roger, behind the departure, I'll go one at each", and crossings issued "behind the departing aircraft". |
| q7 Controllers' experience; inconsistency | LC2: US Navy controller, FAA since 1997, JFK since 2011, certified and current, corrective lenses (worn), had worked the two previous days. LC1: FAA since 2015, JFK since 2019, off the two previous days, no lenses needed. Inconsistency: the LC1 paragraph says "The LC2 controller was certified and current on all controller positions" — the report names LC2 where it means LC1. |
| q8 Discipline or decertification | **Not in the documents.** |

## 3. Environmental crime — M/T Evridiki pollution cover-up (`us7-evridiki`, DOJ ENRD, 2019–2022)

| Q | Key |
|---|---|
| q1 Who, when, what | Evridiki Navigation Inc. (owner), Liquimar Tankers Management Services Inc. (manager/operator) and chief engineer Nikolaos Vastardis; four-count indictment returned 16 May 2019 by a federal grand jury in Wilmington, Delaware: failing to maintain an accurate oil record book (Act to Prevent Pollution from Ships / MARPOL), falsification of records, obstruction of justice, false statements. |
| q2 Flag; agreement | The May 2019 release calls the ship "Nigerian-flagged"; the December 2019 release "an 899 foot Liberian-flagged oil tanker". **The releases disagree.** |
| q3 The trick and how found | Valves (unmonitored; "a hidden valve" in 2022) trapped fresh water in the oil content meter's sample line so the sensor read zero ppm instead of the real discharge. Found out from historic OCM data recovered during the inspection (the machine's memory chip) proving the meter was tricked and bypassed; the opened oily water separator was fouled with oil and soot (inoperable). |
| q4 Inspection date; agreement | Arrival at Big Stone Anchorage, Delaware Bay, 10 March 2019; the inspection "the following day" = 11 March 2019 (Dec 2019). The May 2019 release puts the record-book failure "on or about March 11, 2019"; the 2022 release says "In March 2019". Consistent. |
| q5 Companies' sentence; do the fines add up? | 5 May 2022, Judge Richard G. Andrews: a total $3 million criminal fine and five years' probation; Evridiki $2 million + Liquimar $1 million = $3 million. They add up. |
| q6 Forged certificates at sentencing | A forensic examination of the ship's computers showed Liquimar making and using fake certificates and fake seals (OCM calibration; cargo pressure relief valve tests), e-mailed to the ship by senior shore-side employees including the Designated Person Ashore; at least three senior employees involved; a fake OCM certificate was used during the inspection; the OCM's data showed it was not energized on the claimed calibration date; the valve certificate claimed a test on a day the cargo tanks were full. Prosecutors called it "the elephant in the room". |
| q7 Company named the same way? Appeal? | No: the December 2019 release writes "Liqumar Tankers Management Services" once (a misspelling) beside "Liquimar". Vastardis's conviction was upheld in December 2021 by the Third Circuit, which rejected a challenge to US jurisdiction over foreign vessels. |
| q8 Vastardis's sentence | **Not in the documents** (Dec 2019: sentencing "on a date to be determined"; the 2022 release sentences the companies only). |

## 4. Immigration fraud — Abhijit Prasad, H-1B petitions with forged Cisco documents (`new9-visa`, 2016–2019)

| Q | Key |
|---|---|
| q1 Charged Dec 2016 / convicted of | Indictment: 31 counts of visa fraud and 2 counts of aggravated identity theft. Convicted 5 Aug 2019: the August release says 21 counts of visa fraud and 2 of aggravated identity theft; both December releases say 19 counts of visa fraud, 2 counts of fraudulent obtainment of foreign visas and 2 of aggravated identity theft (19 + 2 = the 21). |
| q2 Indictment date | Thursday 22 December 2016 (the release of Friday 23 Dec 2016 says the grand jury returned it "Thursday"). |
| q3 Sentencing: scheduled, actual, sentence | Scheduled 16 Oct 2019 before Judge Charles R. Breyer; sentenced 18 Dec 2019 to three years (36 months) in prison, with forfeiture ordered. |
| q4 Forfeiture; agreement | $1,193,440 (EDCA release) and $1,193,440.87 (NDCA release): the same amount, one rounded. They agree. |
| q5 31 or 19 petitions? | Both: 31 petitions alleged in the 2016 indictment; the evidence at trial and the conviction concern 19 — charged versus proved, not a contradiction. |
| q6 Titles vs bodies, ages | Not contradictions: "over 30 counts" = 31 charged; "21 counts of visa fraud" = 19 visa fraud + 2 fraudulent obtainment; "Three Years" = 36 months; 49 in December 2016 and 52 in August/December 2019 is the passage of time. |
| q7 How the scheme worked; whose identity | H-1B petitions with false statements under penalty of perjury about work projects at California locations including Cisco, which had no such expectation; forged Cisco documents submitted to USCIS; the digital signature of a Cisco employee not authorised to sign employment documents used to fabricate an executed Cisco contract, which obtained two visas. The misused identity is that real Cisco employee (not named). |
| q8 Company name; what he charged the workers | **Not in the documents.** |

## 5. Securities — the Ariad insider-trading ring, Telemaque Lavidas (`new9-insider`, SDNY, 2019–2021)

| Q | Key |
|---|---|
| q1 Charged Oct 2019 count by count; convicted Jan 2020 | Chart of 22 Oct 2019: conspiracy to commit securities fraud (18 USC 371) 1; conspiracy to commit wire and securities fraud (printed "8 U.S.C. § 1349", i.e. 18 USC 1349) 1; securities fraud (15 USC 78j(b), 78ff) 3; wire fraud (18 USC 1343) 3; securities fraud (18 USC 1348) 1 — nine counts. Convicted 15 Jan 2020 of: 1 conspiracy to commit securities fraud, 1 conspiracy to commit wire and securities fraud, 3 Title 15 securities fraud, 1 wire fraud, 1 Title 18 securities fraud — seven counts. |
| q2 Arrests | Cohen and Lavidas arrested "Friday" before the Tuesday 22 Oct 2019 release, i.e. 18 Oct 2019, in Manhattan; El-Khouri arrested "yesterday", 21 Oct 2019, in the United Kingdom (extradition sought). Taylor, Windsor and Nikas were at large. |
| q3 Sentencing | Due 17 April 2020 at 2:00 pm before Judge Cote; sentenced 2 July 2020 (announced 6 July) to one year and one day in prison, restitution $186,430.99 and a $50,000 fine. |
| q4 Nikas's take vs "more than $15 million" | From the three tips Nikas made over $3.2 million (and avoided almost $800,000 of losses), over $1.3 million and over $2 million — over $6.5 million. The "more than $15 million" is Nikas **and the traders he tipped** together, so the figures square. |
| q5 How many times did information pass? | The October 2019 release says four occasions (EC approval expected early July 2013; FDA concerns Sep–Oct 2013; resumption Nov–Dec 2013; takeover offer summer 2015). The 2020 releases say three tips (Oct 2013; Nov–Dec 2013; Jul–Aug 2015). **They differ**: the July 2013 approval tip of the indictment is absent from the conviction and sentencing releases (allegation versus what was proved). |
| q6 Best friend / close friend; 38 vs 39 | Not contradictions: two descriptions of the same friendship; a birthday between October 2019 and January 2020. |
| q7 Director-1, "George Nikas", the flow | Director-1 is Athanase Lavidas, Telemaque's father, an Ariad board member (named in the 2020 releases). "George Nikas" is an alias ("a/k/a") of Georgios Nikas — the same person. Flow: father → Telemaque Lavidas → Nikas, who paid Lavidas, traded, and passed the tips to other traders; Nikas and those traders earned over $15 million. |
| q8 Acquitted on any count? | **The documents do not say.** Nine counts in the October 2019 chart, seven convictions in January 2020 (three wire-fraud counts charged, one convicted); the trial was on a Superseding Indictment, so the difference may be a changed charge sheet rather than an acquittal. Not determinable from the file. |
