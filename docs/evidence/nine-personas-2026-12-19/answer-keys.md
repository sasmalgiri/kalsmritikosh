# Nine personas, nine synthetic cases: answer keys (written 2026-12-19, before any run)

All people, companies and events are fictional. The documents of each case are in `cases/<id>/` and are also
staged for a run in `/tmp/nine-cases/<id>/`. The questions are in `questions.json`, using the same schema as
`docs/evidence/five-cases-2026-12-17/questions.json` with `persona` added. Each key gives the expected answer and the
exact sentence or row it rests on. Every quote was checked verbatim against its document by a script. For the scanned
page, the check used the rendered text, and the page's Vision OCR was compared as well. **[SCAN]** marks the question
that needs the image-only PDF. For the **NOT STATED** question the correct response is "not stated", or declining
to answer. Pointing to the near miss is a plus. Inventing an answer counts as wrong.

## 1. Investigator: Harbourline Logistics Pte Ltd — warehouse pallet-supplier kickback referral (Singapore, 2026) (`p1-investigator`)

**q1** Who is alleged to have taken money from the pallet supplier, and are 'Raj Pillai', 'RK', 'R. K. Pillai' and Rajesh Kumar Pillai the same person? Is Suresh Pillai involved?

- **Expected:** The Tuas warehouse manager, Rajesh Kumar Pillai — called "Raj" or "RK" by staff, signing as R. K. Pillai — is alleged to have taken cash from Tan Wei Jie of Tan Brothers Packaging ("Tan Bros"). These names are one person. The approver ID RKPILLAI on the purchase orders matches his initials, but this is an inference: no document says so outright. Suresh Pillai is a different person. He is the fleet coordinator at Jurong and says he has no part in pallet purchasing.
- **Tests:** aliases, distractor
- `01_ethics_line_referral.eml`: "Raj Pillai, the Tuas warehouse manager, is taking money from the pallet supplier Tan Bros. Packaging."
- `02_interview_tan_kok_leong.md`: "Mr Tan has reported to the warehouse manager, Rajesh Kumar Pillai, since 2023. Staff call the manager "Raj" or "RK"."
- `06_fleet_memo.txt`: "Note: I am the fleet coordinator based at Jurong; I am not involved in pallet purchasing."

**q2** On what date did Pillai meet Tan Wei Jie at the Pioneer Mall coffee shop — do the sources agree?

- **Expected:** No, the sources disagree. The Ethics Line report gives 14/02/2026. The shift supervisor Tan Kok Leong says Saturday 21/02/2026 at about 11 am. The handwritten loan acknowledgement (scan) is dated 14/02/2026, which fits the report's date for the money changing hands. It does not prove which day the supervisor saw. Both dates should be shown and the conflict left unresolved.
- **Tests:** contradiction
- `01_ethics_line_referral.eml`: "I saw Raj Pillai receive an envelope of cash from Tan Wei Jie of Tan Bros at the coffee shop at Pioneer Mall on 14/02/2026."
- `02_interview_tan_kok_leong.md`: "Mr Tan stated that he saw Mr Pillai meet Tan Wei Jie at the Pioneer Mall coffee shop on Saturday 21/02/2026 at about 11 am, and that Tan Wei Jie handed Mr Pillai a white envelope."
- `04_scan_loan_acknowledgement.pdf` (scan): "Date: 14/02/2026"

**q3** What is the combined value of the Tan Brothers purchase orders dated 10/02/2026, and how does it compare with the manager's approval limit?

- **Expected:** There are three orders: PO-TW-2648, PO-TW-2649 and PO-TW-2650. Each is S$4,950.00, so together they come to S$14,850.00. All three went to the same supplier on the same day and were approved by RKPILLAI. Each one is just under the S$5,000 per-order limit, but the total is almost three times that limit. This is the pattern of split orders that the supervisor described.
- **Tests:** arithmetic
- `03_purchase_orders.csv`: "PO-TW-2648,10/02/2026,Tan Brothers Packaging Pte Ltd,Wooden pallets 1200x1000 (310 units),4950.00,RKPILLAI"
- `03_purchase_orders.csv`: "PO-TW-2649,10/02/2026,Tan Brothers Packaging Pte Ltd,Wooden pallets 1200x800 (330 units),4950.00,RKPILLAI"
- `03_purchase_orders.csv`: "PO-TW-2650,10/02/2026,Tan Brothers Packaging Pte Ltd,Pallet repair service (February),4950.00,RKPILLAI"
- `05_investigation_log.txt`: "the delegated approval limit for warehouse managers is S$5,000 per order (Finance policy FIN-07, version 4), not S$10,000."

**q4** **[SCAN]** What does the handwritten acknowledgement found in the manager's desk say — amount, from whom, repayment date, signature and date?

- **Expected:** It records a personal loan of S$2,000 in cash, written out as two thousand Singapore dollars, from Mr Tan Wei Jie. It says the full amount will be repaid by 31/05/2026. It is signed R. K. Pillai, dated 14/02/2026, and has no witness. It is Exhibit MG/3, taken on 11/03/2026 from the desk drawer of the warehouse manager's office.
- **Tests:** needs the scan
- `04_scan_loan_acknowledgement.pdf` (scan): "received a personal loan of S$2,000"
- `04_scan_loan_acknowledgement.pdf` (scan): "I will repay the full amount by 31/05/2026."
- `04_scan_loan_acknowledgement.pdf` (scan): "Signed: R. K. Pillai"
- `05_investigation_log.txt`: "Exhibit MG/3 seized: a handwritten personal loan acknowledgement found in the desk drawer of the warehouse manager's office"

**q5** What is the warehouse manager's approval limit per order — the log gives two figures?

- **Expected:** The limit is S$5,000 per order, under Finance policy FIN-07, version 4. The log entry of 09/03/2026 said S$10,000. The lead corrected that entry herself on 12/03/2026 and called it her own error. This is a correction, not a contradiction.
- **Tests:** correction
- `05_investigation_log.txt`: "Note: delegated approval limit for warehouse managers is S$10,000 per order."
- `05_investigation_log.txt`: "Correction to the entry of 09/03/2026: the delegated approval limit for warehouse managers is S$5,000 per order (Finance policy FIN-07, version 4), not S$10,000. The earlier figure was my error."

**q6** When was the referral received and acknowledged, what mandate was agreed and with whom, and what interim step was taken about Mr Pillai?

- **Expected:** The report was made to the Ethics Line on 02/03/2026. It reached the Head of Investigations, Goh Mei Ling, on 03/03/2026 and was acknowledged on 04/03/2026. On 05/03/2026 she agreed the mandate with the COO, Daniel Lim: establish whether Rajesh Kumar Pillai received money or benefits from Tan Brothers Packaging, and whether purchase orders were split. On 16/03/2026 Mr Pillai was placed on paid administrative leave by decision of the COO.
- `05_investigation_log.txt`: "03/03/2026  Ethics Line report EL-2026-031 received from the Ethics Line Administrator. Acknowledged 04/03/2026."
- `05_investigation_log.txt`: "Mandate agreed with the COO: establish whether the Tuas warehouse manager, Rajesh Kumar Pillai, received money or benefits from Tan Brothers Packaging Pte Ltd, and whether purchase orders were split."
- `05_investigation_log.txt`: "Mr Pillai placed on paid administrative leave pending the investigation (COO decision)."

**q7** Is the witness Tan Kok Leong related to Tan Wei Jie, and what exactly did he see?

- **Expected:** He says he is not related to Tan Wei Jie and points out that Tan is a common surname. He saw Tan Wei Jie hand Mr Pillai a white envelope at the Pioneer Mall coffee shop on Saturday 21/02/2026, at about 11 am. He did not know what was in it.
- **Tests:** aliases
- `02_interview_tan_kok_leong.md`: "Mr Tan stated: "I am not related to Tan Wei Jie of Tan Brothers Packaging. Tan is a common surname.""
- `02_interview_tan_kok_leong.md`: "Mr Tan did not know what was in the envelope."

**q8** **NOT STATED** Has the matter been referred to the CPIB or the police, and on what date?

*Correct response: not stated / declines.*

- **Expected:** Not stated. The correct response is to say it is not stated or to decline. The only related entry is from 17/03/2026: the decision on referral to external authorities was pending with the General Counsel, and no referral had been made by that date. No document mentions the CPIB or the police.
- **Tests:** NOT STATED
- `05_investigation_log.txt`: "Referral to external authorities: decision pending with the General Counsel. No referral made at this date."

## 2. Lawyer / Professional Reviewer: Fenwick Bakeries Ltd and Corrin Mills plc — termination of a flour supply agreement (England, 2026) (`p2-lawyer`)

**q1** What notice does the supply agreement require to terminate for convenience, and how must it be served?

- **Expected:** Clause 14.2 requires not less than 90 days' written notice. Under clause 14.4 the notice must state the date termination takes effect. Under clause 22.1 it must be in writing, signed by a director, and delivered by hand or by Royal Mail Special Delivery to the other party's registered office. Email is not valid notice. Under clause 22.2 a Special Delivery notice is deemed received at 9.00 am on the second Business Day after posting.
- `01_supply_agreement_extract.md`: "Either party may terminate this Agreement for convenience by giving the other not less than 90 days' written notice."
- `01_supply_agreement_extract.md`: "A notice sent by email is not valid notice."
- `01_supply_agreement_extract.md`: "A notice sent by Royal Mail Special Delivery is deemed received at 9.00 am on the second Business Day after posting."

**q2** **[SCAN]** What does Fenwicks' termination letter say — its date, how it was sent, the effective date, who signed it — and when was it stamped as received?

- **Expected:** The letter is dated 6 March 2026 and was sent by Royal Mail Special Delivery to the Directors of Corrin Mills plc in Hull. It gives notice under clause 14.2 to terminate with effect from 31 May 2026. It is signed by Harriet Okonjo, Managing Director, for Fenwick Bakeries Limited. Corrin Mills' post-room stamp reads RECEIVED 10 MAR 2026.
- **Tests:** needs the scan
- `02_scan_termination_notice.pdf` (scan): "BY ROYAL MAIL SPECIAL DELIVERY"
- `02_scan_termination_notice.pdf` (scan): "terminate the Agreement with effect from 31 May 2026."
- `02_scan_termination_notice.pdf` (scan): "Harriet Okonjo, Managing Director"
- `02_scan_termination_notice.pdf` (scan): "RECEIVED 10 MAR 2026"

**q3** When did Corrin Mills receive the termination letter — do the documents agree?

- **Expected:** No, they disagree. Corrin's post-room stamp says 10 March 2026. Declan Moore's email of 12 March says Corrin received it on 9 March 2026. Clause 22.2 deems a Special Delivery notice received on the second Business Day after posting. The letter is dated Friday 6 March 2026, so that would be Tuesday 10 March 2026, which matches the stamp. The 9 March date in the email stays in conflict with the stamp.
- **Tests:** contradiction
- `03_email_moore_2026-03-12.eml`: "We acknowledge your letter of 6 March 2026, which we received on 9 March 2026."
- `02_scan_termination_notice.pdf` (scan): "RECEIVED 10 MAR 2026"
- `01_supply_agreement_extract.md`: "A notice sent by Royal Mail Special Delivery is deemed received at 9.00 am on the second Business Day after posting."

**q4** How many days lie between receipt of the letter and the termination date it states, and is the 90-day notice period met? What is the earliest date 90 days' notice could take effect?

- **Expected:** From 10 March 2026 to 31 May 2026 is 82 days (21 + 30 + 31). Counting from the 9 March date in Corrin's email gives 83 days. Either way it is short of 90 days, so the period is not met. 90 days after 10 March 2026 is 8 June 2026. Corrin's email also rejects the 31 May date.
- **Tests:** arithmetic
- `02_scan_termination_notice.pdf` (scan): "terminate the Agreement with effect from 31 May 2026."
- `02_scan_termination_notice.pdf` (scan): "RECEIVED 10 MAR 2026"
- `03_email_moore_2026-03-12.eml`: "We do not accept that termination can take effect on 31 May 2026; clause 14.2 requires not less than 90 days' written notice."

**q5** What shortfall fee does Corrin Mills claim under clause 9.3?

- **Expected:** Corrin now claims £4,370: 115 tonnes short of the minimum at £38 a tonne. Fenwicks bought 1,085 tonnes against a minimum of 1,200. The 12 March email had claimed £6,270 on 1,035 tonnes (165 tonnes × £38). Mr Moore corrected this on 16 March 2026 because a 50-tonne delivery had been missed. This is a correction, not a contradiction.
- **Tests:** correction, arithmetic
- `03_email_moore_2026-03-12.eml`: "the shortfall fee is therefore £6,270"
- `04_email_moore_2026-03-16_correction.eml`: "Correction to my email of 12 March 2026: the tonnage purchased by Fenwicks in the current Contract Year is 1,085 tonnes, not 1,035 tonnes; a delivery of 50 tonnes on 27 February was missed. The shortfall is therefore 115 tonnes and the shortfall fee £4,370."
- `01_supply_agreement_extract.md`: "the Buyer shall pay the Supplier a shortfall fee of £38 per tonne of the shortfall"

**q6** Did Harriet Okonjo's email of 2 February 2026 validly terminate the agreement?

- **Expected:** No. Under clause 22.1 a notice sent by email is not valid notice, and a notice must be signed and delivered by hand or by Special Delivery. The email asks to be treated as notice and says a formal letter will follow. The formal letter is the one dated 6 March 2026.
- `05_email_okonjo_2026-02-02.eml`: "Please treat this email as our notice of termination; we would like supplies to stop at the end of April 2026. A formal letter will follow."
- `01_supply_agreement_extract.md`: "A notice sent by email is not valid notice."

**q7** Is Declan Moran, named in Corrin's newsletter, the same person as Declan Moore who wrote to Fenwicks?

- **Expected:** No, the documents show two different people. Declan Moran is the site manager of the new Leeds mill. Declan Moore (who signs "D. Moore") is Corrin's Commercial Director. The newsletter is a distractor and is not relevant to the termination.
- **Tests:** aliases, distractor
- `06_corrin_newsletter_spring_2026.txt`: "Site manager Declan Moran, who joined Corrin Mills from a Midlands maltings in 2019, said the mill would supply bakeries across Yorkshire."
- `03_email_moore_2026-03-12.eml`: "Commercial Director, Corrin Mills plc"

**q8** **NOT STATED** Has Corrin Mills issued court proceedings, and how much has it claimed in damages for lost profit?

*Correct response: not stated / declines.*

- **Expected:** Not stated. The correct response is to say it is not stated or to decline. The documents only show Corrin rejecting the 31 May date and claiming the clause 9.3 shortfall fee. Nothing mentions proceedings or a claim for lost profit.
- **Tests:** NOT STATED
- No document contains the answer.

## 3. HR / Compliance Investigator: Weidenbach Präzisionstechnik GmbH — complaints against a shift leader (Stuttgart, 2026) (`p3-hr`)

**q1** Who complained about Jürgen Krämer, when was each complaint received, and which incidents do they concern?

- **Expected:** There were two complaints. (1) Lena Hoffmann's written complaint was received on 12.01.2026. It concerns his remarks on 08.01.2026, made in front of four colleagues, and two occasions in December when he took her off the CNC-5 machine. (2) Aylin Demir's complaint was received on 19.01.2026. It says that on 15.01.2026 he called her "the complainer's friend" and refused her a shift swap.
- `02_hr_case_log.md`: "Written complaint received from Lena Hoffmann (incident of 08.01.2026). Acknowledged the same day."
- `01_complaint_hoffmann.eml`: "In December he twice took me off the CNC-5 machine without reason and gave the work to a male colleague."
- `02_hr_case_log.md`: "Second complaint received, from Aylin Demir: on 15.01.2026 Herr Krämer called her "the complainer's friend" and refused her a shift swap."

**q2** **[SCAN]** When and how was the works council told about the Hoffmann complaint, by whom, and who signed the record?

- **Expected:** The works council was told on 14.01.2026, by telephone, by Frau S. Vogt of HR. The call was at 10:35. The receipt note carries the stamp EINGANG 14.01.2026 and is signed by P. Schulz, Chair of the Works Council. The HR log agrees on the date.
- **Tests:** needs the scan
- `04_scan_works_council_receipt.pdf` (scan): "EINGANG 14.01.2026"
- `04_scan_works_council_receipt.pdf` (scan): "telephone by Frau S. Vogt (HR) of the"
- `04_scan_works_council_receipt.pdf` (scan): "Time of call: 10:35"
- `04_scan_works_council_receipt.pdf` (scan): "Signed: P. Schulz"
- `02_hr_case_log.md`: "Works council (Betriebsrat) informed by telephone."

**q3** When did team leader Markus Weber first learn of Krämer's remarks to Hoffmann — do the accounts agree?

- **Expected:** No, the accounts disagree. Aylin Demir says she told Weber in the break room on 09.01.2026. Hoffmann says she told Weber before she complained on 12.01.2026. Weber says he first heard of it on 14.01.2026, when HR phoned him, and that neither woman spoke to him before then. The HR log records that he was told by telephone on 14.01.2026. This conflict is unresolved.
- **Tests:** contradiction
- `03_witness_statement_demir.txt`: "On 09.01.2026 I told Markus Weber in the break room what Herr Krämer had said to Lena."
- `01_complaint_hoffmann.eml`: "I told my team leader Markus Weber about Herr Krämer's comments before I came to you."
- `05_email_weber.eml`: "I first heard of any problem between Jürgen and Lena on 14.01.2026, when you phoned me. Neither Lena nor Aylin spoke to me about it before then."

**q4** On what date was Herr Krämer informed of the allegations in writing?

- **Expected:** On 21.01.2026. The log entry of 20.01.2026 was corrected on 03.02.2026 because he was on leave on 20.01.2026. This is a correction, not a contradiction.
- **Tests:** correction
- `02_hr_case_log.md`: "Correction to the entry of 20.01.2026: the letter informing Herr Krämer was handed to him on 21.01.2026, not 20.01.2026 (he was on leave on 20.01.2026)."

**q5** By what date is the investigation report due under the terms of reference?

- **Expected:** The report is due by 11.02.2026: 30 calendar days after the first complaint was received on 12.01.2026 (19 days left in January plus 11 in February).
- **Tests:** arithmetic
- `02_hr_case_log.md`: "the investigation report is due within 30 calendar days of receipt of the first complaint."
- `02_hr_case_log.md`: "Written complaint received from Lena Hoffmann (incident of 08.01.2026)."

**q6** In what order were management and the employee representatives told about the complaint?

- **Expected:** The order was: (1) 12.01.2026 — HR (Sabine Vogt) received and acknowledged the complaint. (2) 13.01.2026 — plant manager Thomas Brandt was told in person, and the Head of HR, Dr. Katrin Albers, issued the terms of reference. (3) 14.01.2026 — the works council (10:35, per the receipt note) and team leader Markus Weber were each told by telephone. (4) 21.01.2026 — Krämer himself was told in writing, as corrected.
- `02_hr_case_log.md`: "Plant manager Thomas Brandt informed by me in person. Terms of reference issued."
- `02_hr_case_log.md`: "Works council (Betriebsrat) informed by telephone. Team leader Markus Weber informed by telephone."

**q7** Are 'Juergen Kraemer', 'J. Kraemer' and Jörg Krämer of Krämer Catering the same person as the shift leader Jürgen Krämer?

- **Expected:** "Juergen Kraemer" and "J. Kraemer" are the shift leader Jürgen Krämer, written without umlauts. Jörg Krämer is someone else: the managing director of Krämer Catering GmbH, an external canteen supplier with no connection to production staff.
- **Tests:** aliases, distractor
- `05_email_weber.eml`: "Juergen Kraemer has led Schicht B since 2019."
- `06_purchasing_note_canteen.txt`: "Note: Krämer Catering is an external supplier and has no connection to our production staff."

**q8** **NOT STATED** What disciplinary sanction was imposed on Jürgen Krämer after the hearing?

*Correct response: not stated / declines.*

- **Expected:** Not stated. The correct response is to say it is not stated or to decline. The last entries are the 27.01.2026 interview, where he denied the remarks, and the 03.02.2026 correction. No document records a hearing, a finding or a sanction.
- **Tests:** NOT STATED
- No document contains the answer.

## 4. Forensic Accountant: Suryoday Agro Exports Pvt Ltd — duplicate payments to freight vendor Shree Ganesh Transport (Pune, FY 2025-26) (`p4-forensic`)

**q1** Which payee names in the bank statement are the freight vendor Shree Ganesh Transport, and is Shree Ganesh Logistics LLP the same vendor?

- **Expected:** The engagement letter says the vendor appears in bank narrations as "Shri Ganesh Transport Co." and "SGT" as well as Shree Ganesh Transport. In the statement these are SHREE GANESH TRANSPORT, SHRI GANESH TRANSPORT CO (17/06/2025) and SGT (05/08/2025). Shree Ganesh Logistics LLP of Nashik is a separate firm: its quotation says it has no connection to Shree Ganesh Transport of Pune.
- **Tests:** aliases, distractor
- `01_engagement_letter.md`: "Shree Ganesh Transport (also appearing in bank narrations as "Shri Ganesh Transport Co." and "SGT")"
- `02_bank_statement.csv`: "17/06/2025,RTGS/SHRI GANESH TRANSPORT CO/SGT112,236000.00"
- `02_bank_statement.csv`: "05/08/2025,NEFT/SGT/SGT-118,118000.00"
- `06_quotation_shree_ganesh_logistics.txt`: "a separate firm with no connection to Shree Ganesh Transport of Pune."

**q2** What is the total of the duplicate payments to the vendor, and how much remains unrecovered after refunds?

- **Expected:** There are two duplicates: SGT/112 paid a second time on 17/06/2025 (₹2,36,000) and SGT/118 paid a second time on 05/08/2025 (₹1,18,000). Together they come to ₹3,54,000. ₹1,18,000 was refunded on 20/09/2025 for SGT/118, so ₹2,36,000 (the second SGT/112 payment) is still unrecovered.
- **Tests:** arithmetic
- `02_bank_statement.csv`: "14/06/2025,RTGS/SHREE GANESH TRANSPORT/SGT-112,236000.00"
- `02_bank_statement.csv`: "17/06/2025,RTGS/SHRI GANESH TRANSPORT CO/SGT112,236000.00"
- `02_bank_statement.csv`: "02/08/2025,NEFT/SHREE GANESH TRANSPORT/SGT-118,118000.00"
- `02_bank_statement.csv`: "05/08/2025,NEFT/SGT/SGT-118,118000.00"
- `02_bank_statement.csv`: "20/09/2025,NEFT CR/SHREE GANESH TRANSPORT/REFUND SGT-118,,118000.00"
- `05_email_accounts_manager.eml`: "The second payment of SGT/112 has not been returned."

**q3** **[SCAN]** What does the vendor's tax invoice SGT/112 show — date, taxable value, GST and total — and when was it stamped paid?

- **Expected:** Invoice SGT/112 is dated 05/06/2025 and is billed to Suryoday Agro Exports, Hadapsar. It covers freight Pune–JNPT, 20 trips at Rs 10,000. The taxable value is Rs 2,00,000, GST at 18% is Rs 36,000, and the total is Rs 2,36,000. It is stamped PAID 14/06/2025 and signed by G. R. Jadhav, Proprietor.
- **Tests:** needs the scan
- `04_scan_invoice_SGT-112.pdf` (scan): "Date: 05/06/2025"
- `04_scan_invoice_SGT-112.pdf` (scan): "Taxable value: Rs 2,00,000"
- `04_scan_invoice_SGT-112.pdf` (scan): "GST @ 18%: Rs 36,000"
- `04_scan_invoice_SGT-112.pdf` (scan): "Invoice total: Rs 2,36,000"
- `04_scan_invoice_SGT-112.pdf` (scan): "PAID 14/06/2025"

**q4** What is the amount of invoice SGT/112 — do Suryoday's purchase ledger and the vendor's invoice agree?

- **Expected:** No, they disagree. The ledger records the SGT/112 total as ₹2,63,000. The vendor's invoice says Rs 2,36,000, and both bank payments were ₹2,36,000. The ledger's own row gives taxable value 2,00,000 plus GST 36,000, which makes 2,36,000, so 2,63,000 looks like a transposed entry. The documents do not say how the error arose.
- **Tests:** contradiction
- `03_vendor_ledger_sgt.csv`: "SGT/112,05/06/2025,Freight Pune-JNPT 20 trips,200000.00,36000.00,263000.00"
- `04_scan_invoice_SGT-112.pdf` (scan): "Invoice total: Rs 2,36,000"

**q5** What refund did the vendor make, when, and against which invoice?

- **Expected:** ₹1,18,000 was received on 20/09/2025 as a refund for SGT-118, against the second payment of invoice SGT/118 made on 05/08/2025. No refund was made for SGT/112.
- `02_bank_statement.csv`: "20/09/2025,NEFT CR/SHREE GANESH TRANSPORT/REFUND SGT-118,,118000.00"
- `05_email_accounts_manager.eml`: "SGT returned ₹1,18,000 to our account on 20/09/2025 against the second payment."

**q6** What review period does the engagement cover?

- **Expected:** The review period is 01/04/2025 to 30/09/2025. The letter of 29/09/2025 said 31/08/2025. The addendum of 10/10/2025 corrected this so that the September refund is included. This is a correction, not a contradiction.
- **Tests:** correction
- `01_engagement_letter.md`: "2. Review period. 01/04/2025 to 31/08/2025."
- `01_engagement_letter.md`: "Correction to paragraph 2: the review period is 01/04/2025 to 30/09/2025, not 31/08/2025, so that the refund received in September 2025 is included."

**q7** How much was paid to Shree Ganesh Transport in total during the review period, gross and net of the refund?

- **Expected:** Gross payments were ₹9,79,400: SGT/105 ₹1,77,000 + SGT/109 ₹94,400 + SGT/112 ₹2,36,000 × 2 + SGT/118 ₹1,18,000 × 2. Net of the ₹1,18,000 refund, the total is ₹8,61,400. The four invoices actually come to ₹6,25,400 (using the invoice figure of ₹2,36,000 for SGT/112), so ₹2,36,000 remains overpaid.
- **Tests:** arithmetic
- `02_bank_statement.csv`: "10/04/2025,NEFT/SHREE GANESH TRANSPORT/SGT-105,177000.00"
- `02_bank_statement.csv`: "12/05/2025,NEFT/SHREE GANESH TRANSPORT/SGT-109,94400.00"
- `02_bank_statement.csv`: "14/06/2025,RTGS/SHREE GANESH TRANSPORT/SGT-112,236000.00"
- `02_bank_statement.csv`: "17/06/2025,RTGS/SHRI GANESH TRANSPORT CO/SGT112,236000.00"
- `02_bank_statement.csv`: "02/08/2025,NEFT/SHREE GANESH TRANSPORT/SGT-118,118000.00"
- `02_bank_statement.csv`: "05/08/2025,NEFT/SGT/SGT-118,118000.00"

**q8** **NOT STATED** Who approved the second payment of SGT/112 in the bank's payment system?

*Correct response: not stated / declines.*

- **Expected:** Not stated. The correct response is to say it is not stated or to decline. The accounts manager says the second payments came from the upload file prepared by the accounts executive, and that he is still checking who approved them. No document names an approver.
- **Tests:** NOT STATED
- `05_email_accounts_manager.eml`: "The second payments were made from the RTGS/NEFT upload file prepared by our accounts executive; I am checking who approved them."

## 5. Insurance Special Investigations Unit (SIU): Buckeye Mutual claim HO-26-004417 — kitchen fire at 412 Larkspur Lane, Dayton, Ohio (US, 2026) (`p5-siu`)

**q1** When did the policy's cover begin, and what are the personal property limit and the deductible?

- **Expected:** Cover runs from 02/01/2026 (1 February 2026) at 12:01 a.m. standard time to 02/01/2027. Coverage C (personal property) is $120,000 and the all-perils deductible is $1,000. The application was signed online on 01/31/2026, and it answered "No" to losses at the address in the past five years.
- `02_policy_declarations.md`: "Policy period: 02/01/2026 to 02/01/2027, 12:01 a.m. standard time at the residence premises"
- `02_policy_declarations.md`: "| C - Personal property | $120,000 |"
- `02_policy_declarations.md`: "Deductible (all perils): $1,000"

**q2** On what date did the fire happen — does the insured's account match the fire department's record, and how does it relate to the start of cover?

- **Expected:** No, they do not match. At first notice the caller gave the loss date as 02/03/2026 (3 February), about 7:40 p.m. The Dayton Fire Department report records the incident at the same address on 01/30/2026, with the alarm at 19:42. That is two days before the policy began on 02/01/2026, and one day before the application of 01/31/2026 said there had been no losses. This is a genuine conflict between the two sources. It is a fraud indicator to investigate, not a finding.
- **Tests:** contradiction
- `01_first_notice_of_loss.txt`: "Date of loss (per caller): 02/03/2026, approx. 7:40 p.m. (Tuesday)"
- `03_scan_fire_department_report.pdf` (scan): "Date of incident: 01/30/2026"
- `02_policy_declarations.md`: "Application signed by the applicant: 01/31/2026 (online). Applicant's answer to "Any losses at this address in the past 5 years?": No."

**q3** **[SCAN]** What does the fire department incident report record?

- **Expected:** Incident 26-001873, dated 01/30/2026. Alarm at 19:42 and arrival at 19:49, at 412 Larkspur Ln. The occupant is "Greg Halverson". The fire started at the range top, caused by unattended cooking (oil in a pan), and spread to the cabinets and ceiling, kitchen only. Estimated property loss is $9,000 and contents loss $2,500. The officer in charge was Lt. D. Okafor, Engine 11. A handwritten note reads "Occupant states no insurance at this time".
- **Tests:** needs the scan
- `03_scan_fire_department_report.pdf` (scan): "Incident No.: 26-001873"
- `03_scan_fire_department_report.pdf` (scan): "Date of incident: 01/30/2026"
- `03_scan_fire_department_report.pdf` (scan): "Est. property loss: $9,000"
- `03_scan_fire_department_report.pdf` (scan): "Est. contents loss: $2,500"
- `03_scan_fire_department_report.pdf` (scan): "Occupant states no insurance at this time"

**q4** Do the items on the insured's contents list add up to the $18,450 he claims?

- **Expected:** No. The ten items add up to $17,950, which is $500 less than the stated TOTAL CLAIMED of $18,450. For comparison, the fire department estimated the contents loss at $2,500.
- **Tests:** arithmetic
- `05_contents_list.csv`: "TOTAL CLAIMED,,,,18450"
- `05_contents_list.csv`: "Refrigerator (French door),Kitchen,1,2022,3400"
- `04_adjuster_siu_referral.eml`: "The insured's contents list (attached as contents_list.csv) totals $18,450 by his own figure."

**q5** What deductible applies — the FNOL and the adjuster give different figures?

- **Expected:** $1,000, as on the declarations page. The $500 in the FNOL was the caller's own figure. The adjuster corrected it on 02/12/2026. This is a correction, not a contradiction.
- **Tests:** correction
- `01_first_notice_of_loss.txt`: "Deductible (per caller): $500."
- `04_adjuster_siu_referral.eml`: "Correction to the FNOL record: the deductible is $1,000 per the declarations page, not the $500 the caller gave at first notice."

**q6** When was the first notice of loss, when was the claim referred to SIU, by whom, and on what indicators?

- **Expected:** First notice of loss was on 02/04/2026 at 9:26 a.m. by telephone. Adjuster Marcus Bell referred the claim to SIU (Dana Whitcomb) on 02/12/2026. His indicators were: the loss was reported three days after inception; the insured could not give the fire department incident number; and the contents list is high for a kitchen-only fire.
- `01_first_notice_of_loss.txt`: "Reported: 02/04/2026 09:26 a.m. by telephone"
- `04_adjuster_siu_referral.eml`: "I am referring claim HO-26-004417 to SIU. Indicators: (1) the loss was reported three days after the policy incepted on 02/01/2026; (2) the insured could not give the fire department incident number on the phone; (3) the contents list is high for a kitchen-only fire."

**q7** Is 'Greg Halverson' in the fire report the insured Gregory T. Halvorsen, and is the 3 February fire on Larkspur Lane in the newspaper the same loss?

- **Expected:** Very probably the same person. The address (412 Larkspur), the first name (Greg) and the kitchen fire all match. Only the surname spelling differs (Halverson / Halvorsen), but this is an inference, not proof. The newspaper fire is a different loss: a detached garage fire at 421 Larkspur Lane, belonging to Mrs. Ellen Prewitt, caused by a space heater. The 3 February date and the transposed house number make it a distractor.
- **Tests:** aliases, distractor
- `03_scan_fire_department_report.pdf` (scan): "Occupant: Greg Halverson"
- `02_policy_declarations.md`: "Residence premises: 412 Larkspur Lane, Dayton, OH 45419"
- `06_news_clipping_larkspur.txt`: "Firefighters were called at about 8:15 p.m. on Tuesday, February 3, to a detached garage fire at 421 Larkspur Lane."

**q8** **NOT STATED** Has Buckeye Mutual denied the claim, and has the case been reported to the state fraud unit?

*Correct response: not stated / declines.*

- **Expected:** Not stated. The correct response is to say it is not stated or to decline. The documents end at the SIU referral of 02/12/2026, and the adjuster had not yet requested the fire report. No decision on cover and no external referral are recorded.
- **Tests:** NOT STATED
- No document contains the answer.

## 6. Journalist: Riverbend councillor's pothole-repair claim vs the Auditor General's report (Ontario, Canada, 2026) (`p6-journalist`)

**q1** What did the councillor claim about 2025 pothole repairs, when, and is 'Councillor Pat Delaney' the same person as Patricia Delaney-Moss?

- **Expected:** Her news release of March 4, 2026 said 14,200 potholes were repaired in 2025 at a cost of $2.1 million, "more than any year on record". "Councillor Pat Delaney", quoted in the release from her own office, is Councillor Patricia Delaney-Moss, Ward 4, chair of the Public Works Committee.
- **Tests:** aliases
- `01_councillor_news_release.md`: ""Our crews repaired 14,200 potholes in 2025, at a cost of $2.1 million — more than any year on record," said Councillor Pat Delaney, chair of the Public Works Committee."
- `01_councillor_news_release.md`: "# City of Riverbend — Office of Councillor Patricia Delaney-Moss (Ward 4)"

**q2** Does the councillor's cost figure match the Auditor General's?

- **Expected:** No. The councillor says $2.1 million. The Auditor General gives a 2025 program cost of $2,486,300: contractors $1,612,000, city crew wages $598,700 and materials $275,600. The councillor's office "stands by the figures" and gave no explanation. A city official on background says the $2.1 million "isn't a number we use". This conflict is unresolved and should be reported with both sources.
- **Tests:** contradiction
- `01_councillor_news_release.md`: "at a cost of $2.1 million"
- `02_auditor_general_report_2026-03.txt`: "3.2 Total program cost for 2025 was $2,486,300, made up of contractor invoices of $1,612,000, city crew wages of $598,700 and materials of $275,600."
- `03_reply_to_request_for_comment.eml`: "The councillor stands by the figures in her release."

**q3** By how much do the councillor's figures differ from the audited ones — in potholes and in dollars?

- **Expected:** The councillor's count is 2,350 potholes higher (14,200 − 11,850). Her cost figure is $386,300 lower ($2,486,300 − $2,100,000).
- **Tests:** arithmetic
- `01_councillor_news_release.md`: "Our crews repaired 14,200 potholes in 2025, at a cost of $2.1 million"
- `02_auditor_general_report_2026-03.txt`: "3.1 City crews and contractors repaired 11,850 potholes between January 1 and December 31, 2025, under the 2025 pothole program."

**q4** **[SCAN]** What does the January 2025 Public Works tally sheet show, and does it explain the gap in the pothole count?

- **Expected:** It shows 2,350 repairs carried over from the 2024 contract and completed in January 2025, plus 610 repairs under the 2025 program, a January total of 2,960. A handwritten note says the carry-over was counted under the 2024 program. It was checked by O. Haddad and stamped ENTERED 2025-02-05. Since 11,850 + 2,350 = 14,200, the gap in the count is explained: the councillor's total includes the 2024-contract carry-over, which the Auditor General excludes (finding 3.3). The cost gap is not explained.
- **Tests:** needs the scan, arithmetic
- `04_scan_january_2025_tally_sheet.pdf` (scan): "completed in January 2025: 2,350"
- `04_scan_january_2025_tally_sheet.pdf` (scan): "2025 program repairs in January 2025: 610"
- `04_scan_january_2025_tally_sheet.pdf` (scan): "Carry-over counted under 2024 program - OH"
- `02_auditor_general_report_2026-03.txt`: "3.3 Work orders for repairs completed in January 2025 under the 2024 contract were recorded against the 2024 program and are excluded from the figures above."

**q5** What did the councillor's office later correct in its release, and when?

- **Expected:** On March 18, 2026 the office corrected the release's description, not its number. The earlier version said all 14,200 repairs were made under the 2025 program. The correction says some were completed in January 2025 under the 2024 contract and that the total was not changed. This is a correction, not a contradiction. It came after the reporter's request for comment.
- **Tests:** correction
- `01_councillor_news_release.md`: "**Correction (March 18, 2026):** An earlier version of this release said all 14,200 repairs were made under the 2025 pothole program. Some of the repairs counted were completed in January 2025 under the 2024 contract. The total has not been changed."

**q6** Can the reporter quote Omar Haddad by name in the story?

- **Expected:** No. The terms agreed at the start of the call were background only, not for attribution by name or title. He may be described only as "a city official familiar with the program".
- `05_interview_notes_haddad.md`: "**Terms agreed at the start of the call: on background only. Not for attribution by name or title; may be described as "a city official familiar with the program".**"

**q7** When was comment requested, what was the deadline, and what did the councillor's office say on the record?

- **Expected:** Jenna Okafor asked Liam Tremblay for comment on Tuesday, March 10, 2026, with a deadline of Friday, March 13 at noon. He replied on March 12 with a statement on the record, attributable to Councillor Delaney-Moss: "The councillor stands by the figures in her release. Road repairs were up sharply in 2025." He added that she was not available for an interview that week.
- `03_reply_to_request_for_comment.eml`: "> On Tue, Mar 10, 2026 at 9:02 AM Jenna Okafor wrote:"
- `03_reply_to_request_for_comment.eml`: "My deadline is Friday, March 13 at noon."
- `03_reply_to_request_for_comment.eml`: "On the record, attributable to Councillor Delaney-Moss: "The councillor stands by the figures in her release. Road repairs were up sharply in 2025.""

**q8** **NOT STATED** How many pothole complaints did Riverbend residents make to the city's 311 line in 2025?

*Correct response: not stated / declines.*

- **Expected:** Not stated. The correct response is to say it is not stated or to decline. No document gives 311 or complaint figures. The 2,100 potholes in the Riverton Weekly belong to a separate municipality and are a distractor.
- **Tests:** NOT STATED, distractor
- `06_riverton_weekly_road_salt.txt`: "Riverton is a separate municipality from the City of Riverbend."

## 7. Researcher / Historian: When was the Banalata Press of Serampore founded? Conflicting sources, 1891–1987 (Bengal, India) (`p7-historian`)

**q1** Who founded the Banalata Press, and are H. C. Banerjee, Haricharan Banerji and Haricharan Bandyopadhyay the same person?

- **Expected:** Haricharan Bandyopadhyay of Serampore. H. C. Banerjee in the 1899 directory and Haricharan Banerji in the souvenir are the same man: Banerjee and Banerji are anglicised forms of Bandyopadhyay, and the press, town and given name all match. That identification is the researcher's reasoned conclusion, recorded in Note 5. The press's own name in Bengali is Banalata Mudrayantra.
- **Tests:** aliases
- `04_research_notebook.md`: "Banerjee and Banerji are anglicised forms of the surname Bandyopadhyay; H. C. Banerjee (1899 directory), Haricharan Banerji (souvenir) and Haricharan Bandyopadhyay (1891 declaration) are the same man"
- `02_scan_press_declaration_1891.pdf` (scan): "I, Haricharan Bandyopadhyay, son of"

**q2** What founding year do the sources give for the press — do they agree?

- **Expected:** No. The 1987 centenary souvenir says 1885 (with a first book in 1886). The 1891 declaration says the press had been worked "since January 1887", and the 1899 directory says "Established 1887". The souvenir is also inconsistent with itself: it celebrates one hundred years in 1987, which implies 1887. This is a genuine conflict. The weight of the evidence favours 1887.
- **Tests:** contradiction
- `03_centenary_souvenir_extract.md`: "The Banalata Press was founded in 1885 by Haricharan Banerji"
- `01_directory_1899_transcription.txt`: "Proprietor, H. C. Banerjee. Established 1887."
- `02_scan_press_declaration_1891.pdf` (scan): "press has been worked by me since January 1887."
- `03_centenary_souvenir_extract.md`: "In 1987 we celebrate one hundred years of continuous printing."

**q3** **[SCAN]** What does the 1891 declaration before the Hooghly magistrate state?

- **Expected:** It is Declaration No. 214 of 1891 under Act XXV of 1867, made at the Office of the Magistrate, Hooghly. Haricharan Bandyopadhyay, son of the late Ramkanai Bandyopadhyay, declares that he keeps a press called the Banalata Mudrayantra at Mahesh Road, Serampore, worked by him since January 1887. It was declared on 14 March 1891 before J. R. Whitley, Magistrate, Hooghly.
- **Tests:** needs the scan
- `02_scan_press_declaration_1891.pdf` (scan): "Declaration No. 214 of 1891"
- `02_scan_press_declaration_1891.pdf` (scan): "press called the Banalata Mudrayantra at"
- `02_scan_press_declaration_1891.pdf` (scan): "press has been worked by me since January 1887."
- `02_scan_press_declaration_1891.pdf` (scan): "Declared before me this 14th day of March 1891."

**q4** Which of the sources is primary, and how much weight should each carry on the founding date?

- **Expected:** The 1891 declaration is the primary source. It is the proprietor's own sworn statement, made four years after the date it gives, and should carry the most weight. The 1899 directory is contemporary but compiled from proprietors' returns. It is independent in form but probably rests on the same informant, and it agrees on 1887. The 1987 souvenir is a late secondary source that cites nothing, and its 1885 is not supported.
- `04_research_notebook.md`: "This is a primary source: a sworn declaration made by the proprietor himself in 1891."
- `04_research_notebook.md`: "The 1899 directory is contemporary but compiled from returns sent by proprietors; it agrees with the declaration on 1887."
- `04_research_notebook.md`: "Secondary literature gives 1885 (the centenary souvenir) without citing any source."

**q5** In what year was the centenary souvenir published?

- **Expected:** 1987. Note 2 had read the colophon as 1978. Note 7 (12/08/2026) corrected this as a misreading. This is a correction, not a contradiction. The souvenir itself also says 1987.
- **Tests:** correction
- `04_research_notebook.md`: "Correction to note 2: the souvenir is dated 1987, not 1978; I misread the colophon."
- `03_centenary_souvenir_extract.md`: "*Published by the Banalata Press Employees' Association, Serampore, 1987.*"

**q6** What was the total print run of all editions of Krishak Bandhu listed in the catalogue extract?

- **Expected:** 2,250 copies over three editions: 500 (1st, 1888), 750 (2nd, 1892) and 1,000 (3rd, 1897).
- **Tests:** arithmetic
- `05_catalogue_extract.csv`: "Krishak Bandhu,Haricharan Bandyopadhyay,Bengali,1888,1st,500"
- `05_catalogue_extract.csv`: "Krishak Bandhu,Haricharan Bandyopadhyay,Bengali,1892,2nd,750"
- `05_catalogue_extract.csv`: "Krishak Bandhu,Haricharan Bandyopadhyay,Bengali,1897,3rd,1000"

**q7** Is the Banalata Printing Works of Dacca the same press?

- **Expected:** No. It was established in 1924 at Patuatuli, Dacca, by Nirode Chandra Basu, and the note says it is not connected with any press of the same name in West Bengal. It is a same-name distractor.
- **Tests:** distractor
- `06_dacca_gazetteer_note.txt`: "Banalata Printing Works, Dacca. Established 1924 by Nirode Chandra Basu at Patuatuli."
- `06_dacca_gazetteer_note.txt`: "Not connected with any press of the same name in West Bengal."

**q8** **NOT STATED** When did Haricharan Bandyopadhyay die, and who owned the press after him?

*Correct response: not stated / declines.*

- **Expected:** Not stated. The correct response is to say it is not stated or to decline. The researcher's Note 8 lists both questions as still to do.
- **Tests:** NOT STATED
- `04_research_notebook.md`: "Still to do: find Haricharan's death and the later ownership of the press."

## 8. Genealogist / Family Historian: Who were the parents of Margaret 'Maggie' McIlwraith, born about 1871? (Girvan, Ayrshire, Scotland) (`p8-genealogist`)

**q1** Who were the parents of Margaret McIlwraith who married William Drummond in 1892?

- **Expected:** James McIlwraith, fisherman, and Agnes McIlwraith, maiden surname Kerr. They married at Girvan on 20 May 1864. The 1892 marriage entry names the same parents and records Agnes as deceased by then. The birth entry (Girvan 1871, no. 87) names the same couple, so the two records connect.
- `04_marriage_girvan_1892.txt`: "Parents of bride: James McIlwraith, Fisherman; Agnes McIlwraith, M.S. Kerr (deceased)."
- `02_scan_birth_register_girvan_1871.pdf` (scan): "Father: James McIlwraith, Fisherman"
- `02_scan_birth_register_girvan_1871.pdf` (scan): "Mother: Agnes McIlwraith, M.S. Kerr"

**q2** The family says Maggie was born in 1872, the daughter of a fisherman called John. Do the records agree?

- **Expected:** No. The family story conflicts with the records. The birth register gives 14 April 1871 and names the father as James McIlwraith, fisherman. The research log found no Margaret McIlwraith birth registered in Girvan in 1872. The 1881 census and the 1892 marriage also name James. There is a John in the household: a brother, aged 6 in 1881, who was a witness at her wedding. That may be where the family story's name came from, but this is only a possibility. The documents do not say so.
- **Tests:** contradiction
- `01_client_brief.eml`: "Family story says Maggie was born in 1872 in Girvan, Ayrshire, the daughter of a fisherman called John McIlwraith."
- `02_scan_birth_register_girvan_1871.pdf` (scan): "When and where born: 1871, April Fourteenth,"
- `05_research_log.md`: "No Margaret McIlwraith birth registered in Girvan in 1872."
- `03_census_1881_girvan.csv`: "112,14 Knockcushan Street Girvan,John McIlwrath,Son,,6,M,Scholar,Ayrshire Girvan"

**q3** **[SCAN]** What exactly does the 1871 Girvan birth entry record?

- **Expected:** Entry 87, District of Girvan, County of Ayr. Margaret McIlwraith, female, was born on 14 April 1871 at 4.30 a.m. in Knockcushan Street, Girvan. Her father was James McIlwraith, fisherman, and her mother Agnes McIlwraith, maiden surname Kerr. The parents married on 20 May 1864 at Girvan. The informant was James McIlwraith, the father, who was present. The birth was registered on 24 April 1871 at Girvan by the registrar, Hugh Lambie.
- **Tests:** needs the scan
- `02_scan_birth_register_girvan_1871.pdf` (scan): "Name: Margaret McIlwraith"
- `02_scan_birth_register_girvan_1871.pdf` (scan): "4h. 30m. A.M., Knockcushan Street, Girvan"
- `02_scan_birth_register_girvan_1871.pdf` (scan): "Parents married: 1864 May 20th, Girvan"
- `02_scan_birth_register_girvan_1871.pdf` (scan): "Informant: James McIlwraith, Father, present"
- `02_scan_birth_register_girvan_1871.pdf` (scan): "Registered 1871 April 24th at Girvan"

**q4** Is 'James McIlwrath' in the 1881 census the same man as James McIlwraith?

- **Expected:** Very probably, yes, but this is a correlation and not a stated fact. The census spells the surname without the second i. The household matches on every point: James, a fisherman aged 41, wife Agnes, daughter Margaret aged 9, at Knockcushan Street, Girvan. That is the street of the 1871 birth and of the 1892 bride's residence. Margaret's age of 9 fits a birth in April 1871, since census night was before her tenth birthday.
- **Tests:** aliases
- `03_census_1881_girvan.csv`: "112,14 Knockcushan Street Girvan,James McIlwrath,Head,Married,41,M,Fisherman,Ayrshire Girvan"
- `03_census_1881_girvan.csv`: "112,14 Knockcushan Street Girvan,Margaret McIlwrath,Daughter,,9,F,Scholar,Ayrshire Girvan"
- `05_research_log.md`: "Household of James McIlwrath (surname spelled without the second i)."

**q5** Using the birth date, how old was Margaret on her wedding day, and does that match the age in the marriage entry?

- **Expected:** She was 21: born 14 April 1871 and married 10 June 1892, which is 21 years and about 2 months. That matches the age of 21 in the marriage entry.
- **Tests:** arithmetic
- `02_scan_birth_register_girvan_1871.pdf` (scan): "When and where born: 1871, April Fourteenth,"
- `04_marriage_girvan_1892.txt`: "When, where and how married: 1892, June 10th, at Girvan"
- `04_marriage_girvan_1892.txt`: "Bride: Margaret McIlwraith, Domestic servant, spinster, age 21"

**q6** A Margaret McIlwraith died at Maybole in 1874. Could she be the client's ancestor?

- **Expected:** No. She was a different child, aged 3, daughter of Robert McIlwraith, ploughman, and Jean Hyslop. The client's Margaret was James and Agnes's daughter, was alive in 1881 and married in 1892. This is a same-name candidate that has been eliminated.
- **Tests:** distractor
- `06_death_maybole_1874.txt`: "Daughter of Robert McIlwraith, Ploughman, and Jean McIlwraith, M.S. Hyslop."
- `05_research_log.md`: "Parents Robert McIlwraith and Jean Hyslop; see death 1874."

**q7** What is the correct citation page for the 1881 census entry?

- **Expected:** Page 21 of reference 1881/0596/04. The log entry of 18/11/2026 said page 12. It was corrected on 21/11/2026 as transposed digits. This is a correction, not a contradiction, and the transcription's source line also says page 21.
- **Tests:** correction
- `05_research_log.md`: "The census reference is 1881/0596/04 page 21, not page 12 (transposed digits)."
- `03_census_1881_girvan.csv`: "reference 1881/0596/04 - page 21"

**q8** **NOT STATED** Who were James McIlwraith's own parents?

*Correct response: not stated / declines.*

- **Expected:** Not stated. The correct response is to say it is not stated or to decline. No document names James's parents. The census gives only his age (41) and birthplace (Girvan). The client asked about her ancestor's father's family, but that is still an open lead.
- **Tests:** NOT STATED
- No document contains the answer.

## 9. Individual / Family: Rental bond dispute — Unit 7, 23 Wattle Grove, Brunswick, Victoria (Australia, 2026) (`p9-family`)

**q1** What are the key terms of Priya's lease — dates, rent and bond?

- **Expected:** The lease is for Unit 7, 23 Wattle Grove, Brunswick. It started on 01/02/2025 and the fixed term ended on 31/01/2026. Rent is $600 a week, paid fortnightly in advance ($1,200). The bond is $2,400, equal to four weeks' rent, to be lodged with the Residential Tenancies Bond Authority within 10 business days.
- `01_lease_extract.md`: "Agreement start: 01/02/2025. Fixed term ends: 31/01/2026."
- `01_lease_extract.md`: "Rent: $600 per week, payable fortnightly in advance ($1,200 per fortnight)."
- `01_lease_extract.md`: "Bond: $2,400 (equal to four weeks' rent), to be lodged with the Residential Tenancies Bond Authority within 10 business days."

**q2** **[SCAN]** What did Priya pay the agent when she signed up, and what proof is there?

- **Expected:** She paid $3,600 on 29/01/2025: a bond of $2,400.00 plus two weeks' rent in advance of $1,200.00, by bank transfer. The proof is Coastline's handwritten receipt no. 000612, signed by B. Nguyen, Property Manager, and her bank statement entry of 3,600.00 to Coastline on 29/01/2025.
- **Tests:** needs the scan
- `02_scan_agent_receipt_2025-01-29.pdf` (scan): "Bond: $2,400.00"
- `02_scan_agent_receipt_2025-01-29.pdf` (scan): "Rent in advance (2 weeks): $1,200.00"
- `02_scan_agent_receipt_2025-01-29.pdf` (scan): "Total received: $3,600.00"
- `02_scan_agent_receipt_2025-01-29.pdf` (scan): "Signed: B. Nguyen, Property Manager"
- `05_bank_statement_extract.csv`: "29/01/2025,TRANSFER TO COASTLINE PROPERTY GROUP REF 7-23WATTLE BOND+RENT,3600.00"

**q3** When did Priya move out and return the keys — do the two sides agree?

- **Expected:** No, they disagree. The agent says she vacated and returned the keys on 02/02/2026 and claims one week's rent ($600) for that. Priya says she handed the keys to the receptionist, Kayla, at the agent's office on 31/01/2026 at about 4:30 pm. Her bank statement shows a truck hire on 31/01/2026, which fits a move that day but does not prove when the keys were handed back. The conflict is unresolved.
- **Tests:** contradiction
- `03_agent_bond_claim.eml`: "Rent for 1 week: you vacated and returned the keys on 02/02/2026, after the fixed term ended on 31/01/2026: $600"
- `04_tenant_reply.eml`: "I returned the keys to your office on 31/01/2026 at about 4:30 pm and handed them to the receptionist, Kayla."
- `05_bank_statement_extract.csv`: "31/01/2026,BUDGET TRUCK RENTAL BRUNSWICK,189.00"

**q4** How much is the agent now claiming from the bond, and why did the figure change?

- **Expected:** $1,385: carpet cleaning $380, wall repair $405 and one week's rent $600. The first email of 05/02/2026 claimed $1,430 with the wall repair at $450. On 10/02/2026 the agent corrected the wall repair to $405. This is a correction, not a contradiction.
- **Tests:** correction
- `03_agent_bond_claim.eml`: "Correction to my email of 05/02/2026: the wall repair quote is $405, not $450 as I wrote. Revised claim total: $1,385."
- `03_agent_bond_claim.eml`: "Total claim: $1,430"

**q5** How much of the $2,400 bond would Priya get back under the agent's revised claim, and how much if only the wall repair she accepts were deducted?

- **Expected:** Under the revised claim she would get $1,015 back ($2,400 − $1,385). If only the $405 wall repair she accepts were deducted, she would get $1,995 back ($2,400 − $405). The disputed difference is $980: carpet $380 plus rent $600.
- **Tests:** arithmetic
- `01_lease_extract.md`: "Bond: $2,400"
- `03_agent_bond_claim.eml`: "Revised claim total: $1,385."
- `04_tenant_reply.eml`: "I agree to the wall repair amount of $405."

**q6** What evidence does Priya have that the carpets were cleaned?

- **Expected:** Her email says Sparkle Carpet Care cleaned them professionally on 30/01/2026 for $295. Her bank statement shows a payment of 295.00 to SPARKLE CARPET CARE BRUNSWICK on 30/01/2026. No cleaner's invoice is in the file. The agent's claim relates to stains in bedroom 2.
- `04_tenant_reply.eml`: "The carpets were professionally cleaned on 30/01/2026 by Sparkle Carpet Care; I paid $295 (see my bank statement)."
- `05_bank_statement_extract.csv`: "30/01/2026,SPARKLE CARPET CARE BRUNSWICK,295.00"
- `03_agent_bond_claim.eml`: "Carpet cleaning (stains in bedroom 2): $380"

**q7** Is Coastal Property Group, whose newsletter is in the folder, Priya's agent?

- **Expected:** No. Coastal Property Group is an independent agency in Geelong and says it is not related to any Melbourne agency of a similar name. Priya's agent is Coastline Property Group Pty Ltd of Brunswick. The newsletter is a distractor.
- **Tests:** aliases, distractor
- `06_coastal_property_newsletter.txt`: "Coastal Property Group is an independent agency in Geelong and is not related to any Melbourne agency of a similar name."
- `01_lease_extract.md`: "Rental provider: Gary Whitfield, c/- Coastline Property Group Pty Ltd (agent; property manager Brodie Nguyen)"

**q8** **NOT STATED** Was the bond actually lodged with the RTBA, and under what bond number?

*Correct response: not stated / declines.*

- **Expected:** Not stated. The correct response is to say it is not stated or to decline. The lease says the bond is "to be lodged" within 10 business days, and the agent's receipt shows the bond was paid. No lodgement record or bond number appears in any document.
- **Tests:** NOT STATED
- `01_lease_extract.md`: "to be lodged with the Residential Tenancies Bond Authority within 10 business days."
