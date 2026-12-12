# Agent eval fair run 7 — six new US public cases from new fields (sources and licences)

Added 2026-11-26 for the AI-50 fair run 7 (`AgentReaderEvalTests`, `.fair7` layout; owner: "it should work for any case"). Solved public matters from fields the eval had not used: cryptocurrency fraud, tax-return-preparer fraud, romance fraud, environmental crime (vessel pollution), sports corruption (soccer bribery) and government procurement bid-rigging. None of their names occurs anywhere else in the repository. Each case folder holds only the documents the app imports (this file sits outside the case folders on purpose, and its name is unique because the test bundle flattens resources).

Text is the publisher's own, fetched 2026-11-26 from the justice.gov press-release API (`https://www.justice.gov/api/v1/press_releases.json?parameters[title]=…`, field `body`; the record whose `url` is the page below), HTML stripped, list items written as "- " lines, never paraphrased. On top of each file: the release title and one line naming the issuing office, the release number (where the API gives one) and the release date. The API labels the FIFA releases with the component "Federal Bureau of Investigation (FBI)" and the Evridiki releases "Energy and Natural Resources Division"; the office line names the publisher shown by the page path and the releases' own text (U.S. Attorney's Office, Eastern District of New York; Environment and Natural Resources Division). One paragraph break inside a sentence of the 2 February 2017 Sunmola release ("wiring / him money", "Homeland Security / Investigations") is re-joined. Link texts such as "is available here." are kept as published.

Licence (all six cases): US Government works (public domain, 17 U.S.C. § 105).

Questions live in `KalsmritikoshTests/AgentReaderEvalTests.swift` (`AgentEval.us7Cases`); answer keys are kept outside the repository.

## us7-airbit (cryptocurrency fraud)

U.S. Attorney's Office, Southern District of New York — AirBit Club, a purported cryptocurrency mining and trading company run as a Ponzi / pyramid scheme: co-founders Pablo Renato Rodriguez and Gutemberg Dos Santos, promoters Cecilia Millan, Karina Chairez and Jackie Aguilar, attorney Scott Hughes (the Hughes Trust Account). Charges (August 2020), Dos Santos's extradition from Panama (November 2020), guilty pleas (March 2023) and sentences (September and October 2023).

| File | Source document | URL |
|---|---|---|
| airbit-2020-08-18-doj-press-release-20-172.txt | Operators Of Global Cryptocurrency Ponzi Scheme And Attorney Charged With Fraud And Money Laundering (20-172) | https://www.justice.gov/usao-sdny/pr/operators-global-cryptocurrency-ponzi-scheme-and-attorney-charged-fraud-and-money |
| airbit-2020-11-30-doj-press-release-20-268.txt | Acting Manhattan U.S. Attorney Announces Extradition Of Co-Founder Of Global Cryptocurrency Ponzi Scheme (20-268) | https://www.justice.gov/usao-sdny/pr/acting-manhattan-us-attorney-announces-extradition-co-founder-global-cryptocurrency |
| airbit-2023-03-08-doj-press-release-23-093.txt | Operators And Attorney Of Global Multi-Million-Dollar Cryptocurrency Ponzi Scheme “AirBit Club” Plead Guilty (23-093) | https://www.justice.gov/usao-sdny/pr/operators-and-attorney-global-multi-million-dollar-cryptocurrency-ponzi-scheme-airbit |
| airbit-2023-09-26-doj-press-release-23-335.txt | Co-Founder Of Global Multimillion-Dollar Cryptocurrency Ponzi Scheme “AirBit Club” Sentenced To 12 Years In Prison (23-335) | https://www.justice.gov/usao-sdny/pr/co-founder-global-multimillion-dollar-cryptocurrency-ponzi-scheme-airbit-club |
| airbit-2023-10-03-doj-press-release-23-349.txt | Operators And Attorney Of Global Multimillion-Dollar Cryptocurrency Ponzi Scheme “AirBit Club” Sentenced To Prison (23-349) | https://www.justice.gov/usao-sdny/pr/operators-and-attorney-global-multimillion-dollar-cryptocurrency-ponzi-scheme-airbit |

## us7-primetime (tax fraud)

U.S. Department of Justice, Tax Division (investigated by IRS-Criminal Investigation) — Primetime Tax Services Inc., a Minneapolis-area return-preparation business: Chatonda Khofi, Ishmael Kosh, Amadou Sangaray, Francis Saygbay and David Mwangi; false dependents from stolen identities, refunds sent to Primetime. Superseding indictment (2013), trial convictions (2015) and sentences (2016).

| File | Source document | URL |
|---|---|---|
| primetime-2013-12-23-doj-tax-division-press-release-13-1363.txt | Four Minneapolis-based Return Preparers Indicted for Conspiracy, Aggravated Identity Theft, Preparing False Returns (13-1363) | https://www.justice.gov/archives/opa/pr/four-minneapolis-based-return-preparers-indicted-conspiracy-aggravated-identity-theft |
| primetime-2015-09-01-doj-tax-division-press-release-15-1074.txt | Two Minnesota-Based Tax Return Preparers Convicted of Conspiracy, Preparing False Returns and Aggravated Identity Theft (15-1074) | https://www.justice.gov/archives/opa/pr/two-minnesota-based-tax-return-preparers-convicted-conspiracy-preparing-false-returns-and |
| primetime-2016-04-14-doj-tax-division-press-release-16-447.txt | Three Minnesota Tax Return Preparers Sentenced to Prison for Conspiracy to Defraud the Government and Filing False Tax Returns (16-447) | https://www.justice.gov/archives/opa/pr/three-minnesota-tax-return-preparers-sentenced-prison-conspiracy-defraud-government-and |

## us7-sunmola (romance fraud)

U.S. Attorney's Office, Southern District of Illinois — Olayinka Ilumsa Sunmola of Lagos, Nigeria, ringleader of a South Africa-based romance scam against women across the United States (fictitious profiles such as "Elias Dyess"; shipments to "Ilumsa Sunmola"; sextortion). Guilty plea after two days of trial (March 2016) and sentence of 324 months / 27 years with $1.7 million restitution (February 2017). The two releases carry no release number.

| File | Source document | URL |
|---|---|---|
| sunmola-2016-03-03-doj-press-release.txt | Nigerian Scammer Convicted Of On-Line Romance Fraud (March 3, 2016) | https://www.justice.gov/usao-sdil/pr/nigerian-scammer-convicted-line-romance-fraud |
| sunmola-2017-02-02-doj-press-release.txt | "Prince Charming" Behind Bars: Nigerian Romance Scammer Nets 27-Year Prison Sentence (February 2, 2017) | https://www.justice.gov/usao-sdil/pr/prince-charming-behind-bars-nigerian-romance-scammer-nets-27-year-prison-sentence |

## us7-evridiki (environmental crime)

U.S. Department of Justice, Environment and Natural Resources Division (Environmental Crimes Section, with the District of Delaware) — the oil tanker M/T Evridiki in Delaware Bay, March 2019: owner Evridiki Navigation Inc., operator Liquimar Tankers Management Services Inc. and Chief Engineer Nikolaos Vastardis; a tricked oil content meter, a false Oil Record Book, false statements to the Coast Guard. Indictment (May 2019), jury conviction (December 2019) and the companies' sentence, $3 million in fines (May 2022).

| File | Source document | URL |
|---|---|---|
| evridiki-2019-05-16-doj-enrd-press-release-19-538.txt | Greek Ship Management Company, Corporate Vessel Owner, and Chief Engineer Indicted for Falsification of Pollution Records, Obstruction of Justice (19-538) | https://www.justice.gov/archives/opa/pr/greek-ship-management-company-corporate-vessel-owner-and-chief-engineer-indicted-0 |
| evridiki-2019-12-20-doj-enrd-press-release-19-1439.txt | Oil Tanker Owner, Operator, and Chief Engineer Convicted for Obstruction of Justice and Concealing Deliberate Pollution (19-1439) | https://www.justice.gov/archives/opa/pr/oil-tanker-owner-operator-and-chief-engineer-convicted-obstruction-justice-and-concealing |
| evridiki-2022-05-05-doj-enrd-press-release-22-476.txt | Oil Tanker Owner and Operator Sentenced for Obstructing Justice and Concealing Deliberate Pollution (22-476) | https://www.justice.gov/archives/opa/pr/oil-tanker-owner-and-operator-sentenced-obstructing-justice-and-concealing-deliberate |

## us7-fifa (sports corruption)

U.S. Attorney's Office, Eastern District of New York (FIFA Task Force) — the FIFA bribery trial: Juan Ángel Napout (Paraguay, CONMEBOL president, FIFA Vice President) and José Maria Marin (Brazil, former CBF head) convicted in December 2017, Manuel Burga (Peru) acquitted; bribes for Copa América, Copa Libertadores, Copa do Brasil and World Cup qualifier rights; Marin sentenced to four years and Napout to nine years (August 2018) with forfeiture and fines. The releases carry no release number.

| File | Source document | URL |
|---|---|---|
| fifa-2017-12-26-doj-press-release.txt | High-Ranking Soccer Officials Convicted in Multi-Million Dollar Bribery Schemes (December 26, 2017) | https://www.justice.gov/usao-edny/pr/high-ranking-soccer-officials-convicted-multi-million-dollar-bribery-schemes |
| fifa-2018-08-22-doj-press-release.txt | Former Brazilian Soccer Official Sentenced to Four Years’ Imprisonment for Racketeering and Corruption Offenses (August 22, 2018) | https://www.justice.gov/usao-edny/pr/former-brazilian-soccer-official-sentenced-four-years-imprisonment-racketeering-and |
| fifa-2018-08-29-doj-press-release.txt | Former FIFA Executive, President of CONMEBOL and Paraguayan Soccer Official Sentenced to Nine Years in Prison for Racketeering and Corruption Offenses (August 29, 2018) | https://www.justice.gov/usao-edny/pr/former-fifa-executive-president-conmebol-and-paraguayan-soccer-official-sentenced-nine |

## us7-kfuel (government procurement bid-rigging)

U.S. Department of Justice, Antitrust Division (with the Civil Division and the Southern District of Ohio) — bid rigging on Defense Department fuel supply contracts for U.S. military bases in South Korea: SK Energy, GS Caltex and Hanjin Transportation (pleas and civil settlements, November 2018), Hyundai Oilbank and S-Oil plus seven Korean individuals in a superseding indictment (March 2019), and Jier Shin Korea and its president Sang Joo Lee (civil settlement, April 2020).

| File | Source document | URL |
|---|---|---|
| kfuel-2018-11-14-doj-antitrust-press-release-18-1503.txt | Three South Korean Companies Agree to Plead Guilty and to Enter into Civil Settlements for Rigging Bids on United States Department of Defense Fuel Supply Contracts (18-1503) | https://www.justice.gov/archives/opa/pr/three-south-korean-companies-agree-plead-guilty-and-enter-civil-settlements-rigging-bids |
| kfuel-2019-03-20-doj-antitrust-press-release-19-249.txt | More Charges Announced in Ongoing Investigation into Bid Rigging and Fraud Targeting Defense Department Fuel Supply Contracts for U.S. Military Bases in South Korea (19-249) | https://www.justice.gov/archives/opa/pr/more-charges-announced-ongoing-investigation-bid-rigging-and-fraud-targeting-defense |
| kfuel-2020-04-08-doj-antitrust-press-release-20-368.txt | DOJ Agrees to Civil Settlement with Additional Firm Involved in Bid Rigging and Fraud Targeting Defense Department Fuel Supply Contracts for U.S. Military Bases in South Korea (20-368) | https://www.justice.gov/archives/opa/pr/doj-agrees-civil-settlement-additional-firm-involved-bid-rigging-and-fraud-targeting-defense |
