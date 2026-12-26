# s38-bec — Vantrell supplier bank change — business e-mail compromise

Run 2026-12-24 00:02, Debug build, disposable ledger, AI live on the owner's own key.
- profession: forensicAccountant
- intake: 11 documents added to the case
- auto-fill: Auto-filled 15 chronology entries, 8 people, 6 money records, 12 exhibits, and 9 tasks — each marked “not reviewed” until you accept it. 6 amounts given a kind by the AI. Amounts found outside bank statements stay out of the money figures until you accept them. 8 roles from the documents added to people.
- review: 5 readings approved as read (callback-recording.m4a · 0:00–5:00; mailbox-audit-recording.mp4 · 0:00–5:00; mendes-call-note.png · Page 1; vendor-change-form.jpg · Page 1; vantrell-statement-april.pdf · Page 1; )

## Questions

### q1 — On the verification call, what reason did the caller give for moving payments to a US account?

_answered in about 15s_

> AI's conclusion: On the call, the man who said he was Marcus Feld blamed new tariff rules. He said the group had opened a US company to clear import duty for American customers, and that dollar receipts now go there so the duty can be offset before the money goes to Germany. The recording is only partly transcribed, and the supplier later told the Controller it never changed its bank.  Checked statements: Dana Whitfield made the call, returning the e-mail about the bank details, and the man who answered said he was Marcus Feld. When asked why the payments were moving away from the German account, he first pointed to new tariff rules. He said the group had opened a US company, which the transcript spells 'Vantral Packaging LLC'. He said the purpose of the US company was to clear import duty for American customers. He said all dollar receipts now go to the US company so the duty can be offset before the money goes on to the German office (transcribed 'Beelfeld'). The bank-change notice names the US beneficiary as Vantrell Packaging LLC. This is the same company the caller transcribed as 'Vantral Packaging LLC', tied by the same LLC name and the same account change. The earlier e-mail gave a different reason: a group treasury review. The call went to the number supplied in the request, not to the vendor-master number. The Controller's note records that Vantrell, reached on the master-file number, said it never changed its bank and had no Markus Feld on staff.
> Confidence: strong · sources: 5
> Source 1: callback-recording.m4a. Opens at the quoted passage.|
> Source 2: bank-change-notice-0a949bee.pdf, p. 1. Opens at the quoted passage.|
> Source 3: vantrell-bank-change.eml. Opens at the quoted passage.|
> Source 4: interview-memo-ap.docx. Opens at the quoted passage.|
> Source 5: mendes-call-note.png. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 9, files 5 · Conflicts: 2
> 5 documents cited · 5 distinct origins after copies, 5 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> 5 passages may contradict this answer — check them

### q2 — What did the mailbox audit find had been set up in the payables clerk's mailbox, and when?

_answered in about 15s_

> AI's conclusion: The audit found an inbox rule, created on the 12th of March at 1522 UTC by an attacker's session that had signed in on the 11th of March. The rule silently moved genuine supplier e-mails into the RSS subscriptions folder and marked them read. The recording is only partly transcribed, and some words in it, such as the rule name, appear garbled.  Checked statements: The payables clerk is Dana Whitfield, the AP Specialist who received the change request. The audit recording concerns Dana Whitfield's mailbox. On the 11th of March she approved an MFA push she did not start, and the attacker signed in from 203.0.113.58. On the 12th of March at 1522 UTC, the same session created an inbox rule, transcribed as being called '2 full stops'. The rule moves matching messages from the real supplier domain (transcribed 'ventral' and 'Saplaya') into the RSS subscriptions folder and marks them read. That folder held 9 genuine e-mails from the supplier, including its reminder of the 2nd of April. The audit says Dana never saw those e-mails. The bank-change e-mail's headers show the same originating IP address as the attacker's sign-in.
> Confidence: strong · sources: 3
> Source 1: interview-memo-ap.docx. Opens at the quoted passage.|
> Source 2: mailbox-audit-recording.mp4. Opens at the quoted passage.|
> Source 3: bank-change-raw-headers.txt. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 8, files 3 · Conflicts: 2
> 3 documents cited · 3 distinct origins after copies, 3 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> 5 passages may contradict this answer — check them

### q3 — What did the supplier's own paper statement warn, and from when would deliveries be put on hold?

_answered in about 30s_

> AI's conclusion: Vantrell's statement of 01.04.2025 warned that its bank details had not changed. It warned that INV-VP-40917 was overdue and should be paid to the usual Commerzbank IBAN, and told the customer to beware of e-mails claiming otherwise. Deliveries would go on credit hold from 15.04.2025 if INV-VP-40917 was still unpaid.  Checked statements: The statement of account is from Vantrell Packaging GmbH to Harlow & Penn, dated 01.04.2025. It warned that invoice INV-VP-40917 was overdue and asked for payment to the usual account. The usual account named is the Commerzbank IBAN DE44 4805 0161 0072 3319 05. It stated that the supplier's bank details had not changed. It told the customer to beware of e-mails claiming otherwise. Deliveries would be placed on credit hold from 15.04.2025. The hold applied if INV-VP-40917 remained unpaid. The statement gives the Bielefeld accounts receivable telephone number as +49 521 555 0134.
> Confidence: strong · sources: 1
> Source 1: vantrell-statement-april.pdf, p. 1. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 8, files 1 · Conflicts: 0
> 5 passages may contradict this answer — check them
> Second AI check: an independent second reading agrees. Both readings give the same dates and amounts.

### q4 — When the controller rang the supplier on its file number, who did she speak to and what was she told?

_answered in about 25s_

> AI's conclusion: According to the handwritten note initialled K.M., the call on 7 Apr to Vantrell's master-file number reached Ilse Brandt of Accounts Receivable. She said Vantrell had never changed its bank and had no 'Markus Feld' on staff. The note comes from an image the briefing still lists for a person to check and transcribe.  Checked statements: The call note records that on 7 Apr the writer called Vantrell on its master-file number. The number called was +49 521 555 0134, at 9:40. Vantrell's own statement gives the same number for its Accounts Receivable in Bielefeld. The writer spoke to Ilse Brandt of Accounts Receivable. She was told Vantrell had never changed its bank. She was told there was no Markus Feld on Vantrell's staff. The note says she then told Rafael and called for an immediate bank recall. The interview memo names Karen Mendes as the Controller.
> Confidence: strong · sources: 3
> Source 1: mendes-call-note.png. Opens at the quoted passage.|
> Source 2: vantrell-statement-april.pdf, p. 1. Opens at the quoted passage.|
> Source 3: interview-memo-ap.docx. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 8, files 3 · Conflicts: 1
> 3 documents cited · 3 distinct origins after copies, 3 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> 5 passages may contradict this answer — check them
> Second AI check: an independent second reading agrees. Both readings give the same dates and amounts.

### q5 — How much was paid to the supplier's genuine German account in 2025 before the change?

_answered in about 45s_

> AI's conclusion: USD 299,190.4 was paid in two wires to Vantrell's Commerzbank IBAN DE44 4805 0161 0072 3319 05 before the change: 142,880 on 2025-01-17 and 156,310.4 on 2025-02-14. The March and April payments went to the First Coastal Bank account instead.  Checked statements: On 2025-01-17, USD 142880 was paid to Commerzbank AG account DE44 4805 0161 0072 3319 05 under WIRE-25-0112. On 2025-02-14, USD 156310.4 was paid to Commerzbank AG account DE44 4805 0161 0072 3319 05 under WIRE-25-0187. The wire portal shows both wires going to beneficiary VANTRELL PACKAGING GMBH at that IBAN, the first for 142880.00. The portal shows the second wire to that beneficiary and IBAN for 156310.40. Vantrell's own April statement names IBAN DE44 4805 0161 0072 3319 05 at Commerzbank as its usual account and says its bank details have not changed. The next payment, on 2025-03-21, went to First Coastal Bank account 8830217745 instead.
> Confidence: strong · sources: 3
> Source 1: ap-payments-vantrell-2025.xlsx. Opens at the quoted passage.|
> Source 2: wire-portal-export.csv. Opens at the quoted passage.|
> Source 3: vantrell-statement-april.pdf, p. 1. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 6, files 3 · Conflicts: 0
> 3 documents cited · 3 distinct origins after copies, 3 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> 5 passages may contradict this answer — check them
> Second AI check: the two readings differed; an AI decided from the documents (checked against every quote). The readings differ on 2025-03-14.

### q6 — Which wires went to the account named in the change-of-bank notice, and what is the net loss after the bank recall?

_answered in about 40s_

> AI's conclusion: Two wires went to the notice's account, First Coastal 8830217745: WIRE-25-0263 (USD 184,260.00) and WIRE-25-0301 (USD 97,415.50). Of the USD 281,675.50 gross loss, only USD 61,200.00 was recovered, so the net loss after the recall is USD 220,475.50, the app's exact sum. No document states this net figure itself.  Checked statements: The change-of-bank notice named account 8830217745 at First Coastal Bank for USD payments. WIRE-25-0263 for 184260.00 was released to account 8830217745. WIRE-25-0301 for 97415.50 was released to account 8830217745. The memo puts the gross loss at USD 281,675.50 before recovery. For the first diverted wire, the beneficiary bank reports the USD 184,260.00 withdrawn by 25 March. Nothing was recovered on that wire. Of WIRE-25-0301's USD 97,415.50, USD 61,200.00 was frozen and returned. The bank's total recovery was USD 61,200.00.
> Confidence: strong · sources: 4
> Source 1: bank-change-notice-0a949bee.pdf, p. 1. Opens at the quoted passage.|
> Source 2: wire-portal-export.csv. Opens at the quoted passage.|
> Source 3: interview-memo-ap.docx. Opens at the quoted passage.|
> Source 4: prairie-national-recall-letter.pdf, p. 1. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 8, files 4 · Conflicts: 1
> 4 documents cited · 4 distinct origins after copies, 4 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> 5 passages may contradict this answer — check them
> Second AI check: an independent second reading agrees. Both readings give the same dates and amounts.

### q7 — Did the controller approve the supplier's bank change?

_answered in about 10s_

> AI's conclusion: The documents disagree, and this is a genuine difference. Form VCR-2025-031 shows an approval in K. Mendes's name dated 03/17/2025. Karen Mendes, the Controller, says she did not approve or sign it, and HR leave records confirm she was absent from 14 to 18 March 2025. The documents do not establish who added the approval.  Checked statements: The vendor change request form VCR-2025-031 for Vantrell's bank details shows an approval in K. Mendes's name dated 03/17/2025. The CFO second-approval line on the form is blank. Dana Whitfield said the form came back signed the same afternoon and she then entered the change. Whitfield did not seek the CFO's second approval because, in her words, the Controller had signed. Karen Mendes, the Controller, said she was on leave from 14 to 18 March 2025 and neither approved nor signed form VCR-2025-031. Mendes believes someone else added her initials; this is her belief, not a finding. HR leave records confirm Mendes was absent on those dates. The forensic accountant's preliminary conclusion is that the change failed policy, including that the CFO approval was never obtained.
> Confidence: strong · sources: 2
> Source 1: vendor-change-form.jpg. Opens at the quoted passage.|
> Source 2: interview-memo-ap.docx. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 8, files 2 · Conflicts: 4
> 2 documents cited · 2 distinct origins after copies, 2 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> 5 passages may contradict this answer — check them

### q8 — Who is the real holder of the Miami account that received the money?

_answered in about 10s_

> Investigations Made Easy can't ground an answer to that yet. Reason: No statement in the case's documents answers the question.  Confidence: weak · sources: 6
> Answer status: Not found
> Source 1: bank-change-notice-0a949bee.pdf, p. 1. Opens at the quoted passage.|
> Source 2: prairie-national-recall-letter.pdf, p. 1. Opens at the quoted passage.|
> Source 3: wire-portal-export.csv. Opens at the quoted passage.|
> Source 4: callback-recording.m4a. Opens at the quoted passage.|
> Source 5: mendes-call-note.png. Opens at the quoted passage.|
> Source 6: vantrell-statement-april.pdf, p. 1. Opens at the quoted passage.|
> Confidence: weak · Evidence: passages 8, files 6 · Conflicts: 0
> 6 documents cited · 6 distinct origins after copies, 6 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.

- spend after this case (Settings ▸ Online): This month: about $109.45 
