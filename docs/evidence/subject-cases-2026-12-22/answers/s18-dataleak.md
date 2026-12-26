# s18-dataleak — Larkfield Health — employee data leak, late notice

Run 2026-12-23 03:13, Debug build, disposable ledger, AI live on the owner's own key.
- profession: compliance
- intake: 11 documents added to the case
- auto-fill: Auto-filled 24 chronology entries, 4 people, 12 exhibits, and 13 tasks — each marked “not reviewed” until you accept it. 4 roles from the documents added to people.
- review: 5 readings approved as read (maddox-interview.m4a · 0:00–5:00; dpc-acknowledgement-letter.pdf · Page 1; dpo-note-ceo-call.png · Page 1; incident-room-whiteboard.jpg · Page 1; staff-town-hall-2025-03-10.mp4 · 0:00–5:00; )

## Questions

### q1 — What reason did the employee give in his interview for taking the customer data?

_answered in about 10s_

> AI's conclusion: In his interview, Conor Maddox said he had already accepted a job at Ardcastle Direct, starting 1 April. He said he wanted his book of customers so he could ring them after moving there. He also said he only wanted names and phone numbers, but the report gave him everything.  Checked statements: The interview is a disciplinary investigation meeting with Conor Maddox on 12 March 2025. Maddox said he had already accepted a job at Ardcastle Direct. He said the new job started on 1 April. He said he wanted his book of customers so he could ring them when he moved over. He said he only wanted names and phone numbers. He said the report gave him everything. He said he had not shared the files with anyone at the new employer.
> Confidence: strong · sources: 1
> Source 1: maddox-interview.m4a. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 7, files 1 · Conflicts: 0
> 3 passages may contradict this answer — check them

### q2 — What did the chief executive tell staff the affected customers would be offered?

_answered in about 10s_

> AI's conclusion: The all-staff town hall recording says every affected customer would get a letter and an offer of 12 months of free credit monitoring, paid by the company. The transcript does not name the speaker, so no document confirms it was the chief executive.  Checked statements: At the staff town hall, staff were told every affected customer would get a letter and an offer of 12 months of free credit monitoring paid by the company (transcribed as 'Lockfield'). Staff were told the contact centre would get a script and a lookup list before the letters go out. The board briefing lists an all-staff town hall on 10 March. The board briefing, presented by the CEO and the DPO, says customer letters are to be sent by 24 March 2025.
> Confidence: strong · sources: 2
> Source 1: staff-town-hall-2025-03-10.mp4. Opens at the quoted passage.|
> Source 2: board-risk-committee-briefing.pptx. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 4, files 2 · Conflicts: 4
> 2 documents cited · 2 distinct origins after copies, 2 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.

### q3 — By what date did the Data Protection Commission ask for a follow-up report, and what is its reference?

_answered in about 5s_

> AI's conclusion: The DPC asked for a follow-up report by 21 March 2025, and its reference is BN-25-0417.  Checked statements: The DPC asked for a follow-up report by 21 March 2025. The DPC's reference is BN-25-0417. The follow-up report is to explain the delay beyond 72 hours and the decision on informing affected individuals. The DPC's letter is dated 10 March 2025 and addressed to Aoife Brennan, Data Protection Officer. The letter acknowledges a notification received on 8 March 2025 at 16:05.
> Confidence: strong · sources: 1
> Source 1: dpc-acknowledgement-letter.pdf, p. 1. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 5, files 1 · Conflicts: 0

### q4 — What did the CEO want to do before notifying the regulator, according to the DPO's handwritten note?

_answered in about 20s_

> AI's conclusion: According to the DPO's note of the call with G. Feeney, the CEO wanted to wait for forensics before notifying, and the DPO told him the clock was already running.  Checked statements: The note records a call with G. Feeney at 15:00 on 4/3. The note says he wanted to wait. What he wanted to wait for was forensics, before notifying. The note's author told him the clock was already running. The board briefing names Gerard Feeney as CEO and Aoife Brennan as DPO, which matches the note's G. Feeney and A.B.
> Confidence: strong · sources: 2
> Source 1: dpo-note-ceo-call.png. Opens at the quoted passage.|
> Source 2: board-risk-committee-briefing.pptx. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 5, files 2 · Conflicts: 4
> 2 documents cited · 2 distinct origins after copies, 2 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> Second AI check: an independent second reading agrees. Both readings give the same dates and amounts.

### q5 — How many affected policyholders had their bank IBAN in the leaked data?

_answered in about 5s_

> AI's conclusion: 4,551 policyholders had their bank IBAN in the leaked data, according to the breach register's breakdown for BR-25-003. That is out of 18,412 affected policyholders in total.  Checked statements: The breach register's category breakdown for BR-25-003 lists 4551 policyholders affected by the Bank IBAN data category. The breach register records 18412 policyholders affected in total by BR-25-003. The incident report says the exports included bank IBANs for direct-debit payers. The DPO's assessment confirms the leaked data included bank IBANs.
> Confidence: strong · sources: 3
> Source 1: breach-register-2025.xlsx. Opens at the quoted passage.|
> Source 2: incident-report-inc-25-0309.pdf, p. 1. Opens at the quoted passage.|
> Source 3: dpo-breach-assessment.docx. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 4, files 3 · Conflicts: 4
> 3 documents cited · 3 distinct origins after copies, 3 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.

### q6 — To which external account were the extracts uploaded, and how many policyholders did those extracts cover in total?

_answered in about 15s_

> AI's conclusion: The extracts were uploaded to the personal CloudBox account cmaddox.home@example.net, and they covered 18,412 unique policyholders in total. The documents agree on that figure; the whiteboard's "~18.4k" is the same number rounded.  Checked statements: cmaddox uploaded extract_0227.csv to cmaddox.home@example.net (CloudBox personal). cmaddox uploaded extract_0228.csv to the same CloudBox personal account. cmaddox uploaded extract_0302.csv to the same CloudBox personal account. The formal escalation describes three full policyholder extracts by cmaddox uploaded to an outside storage account. The incident report states the three exports totalled 18,412 unique policyholders. The DPO assessment states 18,412 policyholders are affected. The breach register records 18412 records for BR-25-003. The incident-room whiteboard gives the records as about 18.4k, which is consistent with 18,412 within rounding.
> Confidence: strong · sources: 6
> Source 1: dlp-log-extract-f6833f0a.csv. Opens at the quoted passage.|
> Source 2: okonjo-escalation-to-dpo.eml. Opens at the quoted passage.|
> Source 3: incident-report-inc-25-0309.pdf, p. 1. Opens at the quoted passage.|
> Source 4: dpo-breach-assessment.docx. Opens at the quoted passage.|
> Source 5: breach-register-2025.xlsx. Opens at the quoted passage.|
> Source 6: incident-room-whiteboard.jpg. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 8, files 6 · Conflicts: 5
> 6 documents cited · 6 distinct origins after copies, 6 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> Second AI check: an independent second reading agrees. Both readings give the same dates and amounts.

### q7 — When did Larkfield become aware of the breach, and was the regulator notified within 72 hours?

_answered in about 25s_

> AI's conclusion: By the DPO's own records, Larkfield became aware on 4 March 2025 at 11:30, so the deadline was 7 March 2025 at 11:30. The DPC received the notification on 8 March 2025 at 16:05, which is not within 72 hours. The board briefing and breach register give 5 March and say 'within 72 hours'. That is a genuine difference with the DPO's assessment, the escalation e-mail, the chat and the DPC's own letter, which asks Larkfield to explain the delay beyond 72 hours.  Checked statements: The DPO states she became aware of the breach on 4 March 2025 at 11:30. The DPO's assessment puts the end of the 72-hour notification period at 7 March 2025 at 11:30. Ruth Okonjo's formal escalation e-mail to the DPO is dated 4 March 2025 at 11:30. In the Teams chat, the DPO started the 72-hour clock on 04/03/2025 at 11:31. The DPO's handwritten note records a call with G. Feeney on 4/3 at 15:00. The note records that he wanted to wait before notifying. The note records that the DPO told him the clock was already running. The DPO recommended notifying the DPC on 5 March 2025, but the management decision was still awaited. At 14:15 on 07/03/2025 the DPO confirmed the notification had still not gone in. The notification was submitted through the DPC portal at 16:05 on 8 March 2025, after the Chief Executive approved it. The DPC acknowledges receiving the notification on 8 March 2025 at 16:05. The DPC asks for a follow-up report explaining the delay beyond 72 hours. The board briefing, by contrast, dates Larkfield's awareness to 5 March, a genuine difference from the DPO's 4 March date. The board briefing describes the 8 March 16:05 notification as within 72 hours of awareness. The breach register records BR-25-003 as detected 2025-03-03, DPO aware 2025-03-05, DPC notified 2025-03-08, and 'Within 72h' as Yes. At the staff town hall, the speaker said the DPC was told well inside the 72 hours. Information Security first mentioned the DLP alert to the DPO on 03/03/2025 at 09:20, as probably a false positive.
> Confidence: strong · sources: 8
> Source 1: dpo-breach-assessment.docx. Opens at the quoted passage.|
> Source 2: okonjo-escalation-to-dpo.eml. Opens at the quoted passage.|
> Source 3: teams-chat-okonjo-brennan.txt. Opens at the quoted passage.|
> Source 4: dpo-note-ceo-call.png. Opens at the quoted passage.|
> Source 5: dpc-acknowledgement-letter.pdf, p. 1. Opens at the quoted passage.|
> Source 6: board-risk-committee-briefing.pptx. Opens at the quoted passage.|
> Source 7: breach-register-2025.xlsx. Opens at the quoted passage.|
> Source 8: staff-town-hall-2025-03-10.mp4. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 17, files 8 · Conflicts: 10
> 8 documents cited · 8 distinct origins after copies, 8 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> 5 passages may contradict this answer — check them

### q8 — What fine did the Data Protection Commission impose on Larkfield for this breach?

_answered in about 5s_

> Investigations Made Easy can't ground an answer to that yet. Reason: No statement in the case's documents answers the question.  Confidence: weak · sources: 1
> Answer status: Not found
> Source 1: dpc-acknowledgement-letter.pdf, p. 1. Opens at the quoted passage.|
> Confidence: weak · Evidence: passages 4, files 1 · Conflicts: 0

- spend after this case (Settings ▸ Online): This month: about $61.13 
