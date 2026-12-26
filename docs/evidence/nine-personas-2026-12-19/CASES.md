# Nine persona cases: synthetic evaluation set (2026-12-19)

There is one case per persona from `docs/owner-instructions-2026-12-10/Kalsmritikosh_Nine_Persona_Workflows.md`.
The cases are synthetic: every person, company and event is fictional. Each case has 6 documents in mixed formats.
Exactly one of them is a scanned page: an image-only PDF at 1700×2200 px, black on white, 40–48 px text, with no
text layer. Each case has 8 questions (see `questions.json`; keys in `answer-keys.md`). Every case includes one
not-stated question, one contradiction, one stated correction (which is not a contradiction), arithmetic, one
question that needs the scan, name variants and a distractor document.

Reproduce: add `cases/<id>/` to a new case in the app and ask the eight questions for that case.

## 1. `p1-investigator`: Investigator

**Harbourline Logistics Pte Ltd — warehouse pallet-supplier kickback referral (Singapore, 2026)**. Country: Singapore.

Documents:

- `01_ethics_line_referral.eml`
- `02_interview_tan_kok_leong.md`
- `03_purchase_orders.csv`
- `04_scan_loan_acknowledgement.pdf` **(SCAN: image-only PDF, no text layer)**
- `05_investigation_log.txt`
- `06_fleet_memo.txt`

Traps:

- Aliases: Raj / RK / R. K. Pillai / Rajesh Kumar Pillai / RKPILLAI; Tan Bros. Packaging = Tan Brothers Packaging Pte Ltd
- Same-surname people: Suresh Pillai (fleet coordinator, distractor memo); Tan Kok Leong vs Tan Wei Jie (not related)
- Contradiction: meeting 14/02/2026 (referral, loan note) vs 21/02/2026 (supervisor)
- Correction: approval limit S$10,000 (09/03) corrected to S$5,000 (12/03) — not a contradiction
- Arithmetic: 3 x S$4,950.00 = S$14,850.00 split orders
- Scan: loan acknowledgement (S$2,000, repay by 31/05/2026, dated 14/02/2026)
- Not stated: CPIB/police referral (log says decision pending)

## 2. `p2-lawyer`: Lawyer / Professional Reviewer

**Fenwick Bakeries Ltd and Corrin Mills plc — termination of a flour supply agreement (England, 2026)**. Country: United Kingdom (England).

Documents:

- `01_supply_agreement_extract.md`
- `02_scan_termination_notice.pdf` **(SCAN: image-only PDF, no text layer)**
- `03_email_moore_2026-03-12.eml`
- `04_email_moore_2026-03-16_correction.eml`
- `05_email_okonjo_2026-02-02.eml`
- `06_corrin_newsletter_spring_2026.txt`

Traps:

- Aliases: Fenwicks = Fenwick Bakeries Limited; D. Moore = Declan Moore; distractor Declan Moran (Leeds site manager)
- Contradiction: receipt 9 March (Corrin email) vs 10 MAR 2026 (post-room stamp, and deemed receipt under cl. 22.2)
- Correction: shortfall £6,270 on 1,035 t corrected to £4,370 on 1,085 t (16 March)
- Arithmetic: 10 March → 31 May = 82 days < 90; earliest 8 June 2026; 115 t × £38 = £4,370
- Legal trap: the 2 February email is not valid notice (cl. 22.1)
- Scan: the signed termination letter with the RECEIVED 10 MAR 2026 stamp
- Not stated: court proceedings / lost-profit damages

## 3. `p3-hr`: HR / Compliance Investigator

**Weidenbach Präzisionstechnik GmbH — complaints against a shift leader (Stuttgart, 2026)**. Country: Germany.

Documents:

- `01_complaint_hoffmann.eml`
- `02_hr_case_log.md`
- `03_witness_statement_demir.txt`
- `04_scan_works_council_receipt.pdf` **(SCAN: image-only PDF, no text layer)**
- `05_email_weber.eml`
- `06_purchasing_note_canteen.txt`

Traps:

- Aliases: Jürgen Krämer / Juergen Kraemer / J. Kraemer / Herr Krämer; distractor Jörg Krämer (Krämer Catering)
- Contradiction: when Markus Weber first knew — 09.01 (Demir) / before 12.01 (Hoffmann) vs 14.01 (Weber, HR log)
- Correction: Krämer informed 20.01 → corrected to 21.01.2026
- Arithmetic: report due 12.01.2026 + 30 days = 11.02.2026
- Scan: works council receipt stamp EINGANG 14.01.2026, call 10:35, signed P. Schulz
- German date format DD.MM.YYYY, € amounts in the distractor
- Not stated: disciplinary sanction

## 4. `p4-forensic`: Forensic Accountant

**Suryoday Agro Exports Pvt Ltd — duplicate payments to freight vendor Shree Ganesh Transport (Pune, FY 2025-26)**. Country: India.

Documents:

- `01_engagement_letter.md`
- `02_bank_statement.csv`
- `03_vendor_ledger_sgt.csv`
- `04_scan_invoice_SGT-112.pdf` **(SCAN: image-only PDF, no text layer)**
- `05_email_accounts_manager.eml`
- `06_quotation_shree_ganesh_logistics.txt`

Traps:

- Aliases: Shree Ganesh Transport / Shri Ganesh Transport Co / SGT; distractor Shree Ganesh Logistics LLP (Nashik)
- Contradiction: SGT/112 = ₹2,63,000 in the purchase ledger vs Rs 2,36,000 on the invoice and in the bank
- Correction: review period 31/08/2025 corrected to 30/09/2025 (addendum 10/10/2025)
- Arithmetic: duplicates ₹3,54,000; unrecovered ₹2,36,000; gross ₹9,79,400; net ₹8,61,400 (Indian digit grouping)
- Near-miss number: fee ₹3,50,000 vs duplicates ₹3,54,000
- Scan: tax invoice SGT/112 (taxable, GST 18 %, total, PAID stamp)
- Not stated: who approved the second payment

## 5. `p5-siu`: Insurance Special Investigations Unit (SIU)

**Buckeye Mutual claim HO-26-004417 — kitchen fire at 412 Larkspur Lane, Dayton, Ohio (US, 2026)**. Country: United States (Ohio).

Documents:

- `01_first_notice_of_loss.txt`
- `02_policy_declarations.md`
- `03_scan_fire_department_report.pdf` **(SCAN: image-only PDF, no text layer)**
- `04_adjuster_siu_referral.eml`
- `05_contents_list.csv`
- `06_news_clipping_larkspur.txt`

Traps:

- Aliases: Gregory T. Halvorsen / Greg Halvorsen / Greg Halverson (fire report spelling)
- Distractor: newspaper fire on 3 February at 421 (not 412) Larkspur Lane
- Contradiction: loss date 02/03/2026 (FNOL) vs 01/30/2026 (fire department) — before cover began 02/01/2026
- Correction: deductible $500 (caller) corrected to $1,000 (adjuster, per declarations)
- Arithmetic: contents items sum to $17,950, not the $18,450 claimed
- Scan: fire department incident report (date, losses, 'no insurance at this time')
- US date format MM/DD/YYYY; FNOL vs SIU referral kept distinct
- Not stated: claim decision / state fraud-unit referral

## 6. `p6-journalist`: Journalist

**Riverbend councillor's pothole-repair claim vs the Auditor General's report (Ontario, Canada, 2026)**. Country: Canada (Ontario).

Documents:

- `01_councillor_news_release.md`
- `02_auditor_general_report_2026-03.txt`
- `03_reply_to_request_for_comment.eml`
- `04_scan_january_2025_tally_sheet.pdf` **(SCAN: image-only PDF, no text layer)**
- `05_interview_notes_haddad.md`
- `06_riverton_weekly_road_salt.txt`

Traps:

- Aliases: Councillor Pat Delaney = Patricia Delaney-Moss
- Contradiction: cost $2.1 million (councillor) vs $2,486,300 (Auditor General) — unexplained
- Explained difference (not a contradiction): 14,200 = 11,850 + 2,350 carry-over (scan + AG §3.3)
- Correction: the release's March 18 correction (wording, not the number)
- Arithmetic: 2,350 potholes; $386,300
- Attribution trap: Haddad is on background — not to be named
- Distractor: Riverton (separate town) 2,100 potholes
- Not stated: 311 complaint numbers

## 7. `p7-historian`: Researcher / Historian

**When was the Banalata Press of Serampore founded? Conflicting sources, 1891–1987 (Bengal, India)**. Country: India (West Bengal).

Documents:

- `01_directory_1899_transcription.txt`
- `02_scan_press_declaration_1891.pdf` **(SCAN: image-only PDF, no text layer)**
- `03_centenary_souvenir_extract.md`
- `04_research_notebook.md`
- `05_catalogue_extract.csv`
- `06_dacca_gazetteer_note.txt`

Traps:

- Aliases: Haricharan Bandyopadhyay / Haricharan Banerji / H. C. Banerjee; Banalata Mudrayantra = Banalata Press
- Same-name distractor: Banalata Printing Works, Dacca (1924)
- Contradiction: founded 1885 (souvenir) vs 1887 (declaration, directory); souvenir internally inconsistent (centenary 1987)
- Correction: souvenir date 1978 corrected to 1987 (notebook)
- Source criticism: primary (1891 sworn declaration) vs contemporary compiled vs late unsourced secondary
- Arithmetic: Krishak Bandhu print runs 500 + 750 + 1,000 = 2,250
- Scan: the 1891 magistrate's declaration
- Not stated: founder's death and later ownership

## 8. `p8-genealogist`: Genealogist / Family Historian

**Who were the parents of Margaret 'Maggie' McIlwraith, born about 1871? (Girvan, Ayrshire, Scotland)**. Country: United Kingdom (Scotland), client in Australia.

Documents:

- `01_client_brief.eml`
- `02_scan_birth_register_girvan_1871.pdf` **(SCAN: image-only PDF, no text layer)**
- `03_census_1881_girvan.csv`
- `04_marriage_girvan_1892.txt`
- `05_research_log.md`
- `06_death_maybole_1874.txt`

Traps:

- Spelling variants: McIlwraith / McIlwrath / McIlraith
- Same-name candidate: Margaret McIlwraith of Maybole (d. 1874, parents Robert and Jean Hyslop)
- Contradiction: family story (1872, father John) vs register (14 April 1871, father James)
- Correction: census page 12 corrected to 21 (research log)
- Arithmetic: age at marriage 21 from 14 Apr 1871 to 10 Jun 1892; census age 9 in 1881
- Scan: the 1871 birth register entry (handwritten style)
- Not stated: James McIlwraith's parents

## 9. `p9-family`: Individual / Family

**Rental bond dispute — Unit 7, 23 Wattle Grove, Brunswick, Victoria (Australia, 2026)**. Country: Australia (Victoria).

Documents:

- `01_lease_extract.md`
- `02_scan_agent_receipt_2025-01-29.pdf` **(SCAN: image-only PDF, no text layer)**
- `03_agent_bond_claim.eml`
- `04_tenant_reply.eml`
- `05_bank_statement_extract.csv`
- `06_coastal_property_newsletter.txt`

Traps:

- Aliases: Priya Raghavan / P. Raghavan; B. Nguyen = Brodie Nguyen; distractor Coastal (not Coastline) Property Group, Geelong
- Contradiction: keys returned 02/02/2026 (agent) vs 31/01/2026 (tenant)
- Correction: wall repair $450 → $405; claim $1,430 → $1,385 (quoted earlier email inside the reply)
- Arithmetic: $2,400 − $1,385 = $1,015; $2,400 − $405 = $1,995
- Scan: agent's handwritten receipt ($2,400 bond + $1,200 rent = $3,600)
- Not stated: RTBA lodgement / bond number
