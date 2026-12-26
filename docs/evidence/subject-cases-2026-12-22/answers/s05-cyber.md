# s05-cyber — Harrowmere Valley Water — ransomware and sold access

Run 2026-12-22 22:30, Debug build, disposable ledger, AI live on the owner's own key.
- profession: investigator
- intake: 12 documents added to the case
- auto-fill: Auto-filled 29 chronology entries, 8 people, 8 money records, 13 exhibits, and 15 tasks — each marked “not reviewed” until you accept it. 8 amounts given a kind by the AI. Amounts found outside bank statements stay out of the money figures until you accept them. 8 roles from the documents added to people.
- review: 5 readings approved as read (locker-note.png · Page 1; pritchard-bank-statement-scan.pdf · Page 1; crypto-atm-receipt.jpg · Page 1; control-room-bodycam.mp4 · 0:00–5:00; pritchard-interview.m4a · 0:00–5:00; )

## Questions

### q1 — Where did the contractor say he met the man who bought his login, and what name did that man use?

_answered in about 10s_

> AI's conclusion: In the police interview, Owen Pritchard said he met the man at the Lantern Rooms bar near Temple Meads in Bristol, and the man called himself only 'Teague'. The interview is an audio transcript that has not yet been fully checked by a person. No document states that 'Teague' is the chat contact nightjar_ops.  Checked statements: Owen Pritchard was interviewed by the Regional Cyber Crime Unit about how the attackers got his VPN password. Pritchard said he was approached in December and then met the man in person. He said the meeting was at the Lantern Rooms bar near Temple Meads in Bristol. He said the man called himself Teague and only ever used that name. He said the man claimed to be a penetration tester doing an authorised test and needed a real account. He said he gave the man the password written on a beer mat. Separately, on the seized phone the chat contact is named nightjar_ops, and that contact referred to meeting that night.
> Confidence: strong · sources: 2
> Source 1: pritchard-interview.m4a. Opens at the quoted passage.|
> Source 2: chat-export-nightjar.txt. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 7, files 2 · Conflicts: 0
> 2 documents cited · 2 distinct origins after copies, 2 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.

### q2 — At what time on the morning of the attack was pump station four switched to manual control?

_answered in about 20s_

> AI's conclusion: According to the control-room bodycam transcript, pump station 4 went to manual at "615". The transcript gives no date and does not write out the time as hours and minutes. It has not yet been checked by a person, so the time should be confirmed against the recording itself.  Checked statements: On the bodycam, someone orders pump station 4 switched to manual. The bodycam records an instruction to log the switch to manual at 615. The bodycam records PS4 going manual at 615. At the time of the recording, every screen on the corporate side showed the ransom message.
> Confidence: strong · sources: 1
> Source 1: control-room-bodycam.mp4. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 4, files 1 · Conflicts: 0
> Second AI check: an independent second reading agrees. Both readings give the same dates and amounts.

### q3 — How much did Calderline Digital pay into the contractor's personal account, and on what date?

_answered in about 35s_

> AI's conclusion: Calderline Digital Ltd paid 18,750.00 into Mr O. Pritchard's Northgate Building Society account on 29 Jan, in the January 2025 statement, with the reference "CONSULTANCY JAN". This comes from a scanned statement that the case notes say still needs a person to check its transcription.  Checked statements: The statement shows a payment of 18,750.00 into the account from Calderline Digital Ltd on 29 Jan, bringing the balance to 21,063.93. The 29 Jan payment carries the reference "Consultancy Jan". The statement is for Mr O. Pritchard's current account and covers 01/01/2025 to 31/01/2025. The account holder is named as Mr O. Pritchard. The same account received a salary of 2,640.00 from Tamsin Controls Ltd on 06 Jan. The offboarding memo names Owen Pritchard as the contractor supplied to HVWA by Tamsin Controls Ltd. In the chat, nightjar_ops said the first half had been paid via Calderline and that the invoice says consultancy. On 2025-01-29, Owen told nightjar_ops in the chat that the money had landed.
> Confidence: strong · sources: 3
> Source 1: pritchard-bank-statement-scan.pdf. Opens at the quoted passage.|
> Source 2: offboarding-memo.docx. Opens at the quoted passage.|
> Source 3: chat-export-nightjar.txt. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 8, files 3 · Conflicts: 2
> 3 documents cited · 3 distinct origins after copies, 3 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> 4 passages may contradict this answer — check them
> Second AI check: an independent second reading agrees. Both readings give the same dates and amounts.

### q4 — What amount was the second instalment for the credentials supposed to be?

_answered in about 20s_

> AI's conclusion: £12k, according to the locker note signed "O.P.". It was to be paid in cash or BTC after the attackers were in. No document states what amount, if any, was actually sent.  Checked statements: The locker note gives the second instalment as £12k, payable in cash or BTC. The locker note ties this second part to nightjar and to the time after "they're in". In the chat, Owen asked where the rest was, and nightjar_ops replied that it had been sent to his wallet; no amount is given.
> Confidence: strong · sources: 2
> Source 1: locker-note.png. Opens at the quoted passage.|
> Source 2: chat-export-nightjar.txt. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 3, files 2 · Conflicts: 0
> 2 documents cited · 2 distinct origins after copies, 2 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> Second AI check: an independent second reading agrees. Both readings give the same dates and amounts.

### q5 — What is the total of the incident costs recorded in the authority's cost tracker?

_answered in about 35s_

> AI's conclusion: The cost lines in the tracker add up to GBP 264,210. This figure comes from the app's sum; the tracker itself states no total. It does not include any ransom payment, and the GBP 25,000 insurance excess appears only as a note, not as a cost line.  Checked statements: The tracker lists the Kestrel Forensics LLP incident response retainer at 86500 GBP. The tracker lists out-of-hours operator overtime at 31240 GBP. The tracker lists a replacement storage array from Brightmoor Systems at 54800 GBP. The tracker lists a workstation rebuild of 214 units from Brightmoor Systems at 42800 GBP. The tracker lists customer notification letters from Dalesprint Ltd at 9620 GBP. The tracker lists 12 months of credit monitoring from SafeLedger UK at 21300 GBP. The tracker lists legal advice from Orme & Castell Solicitors at 17950 GBP. A note in the tracker records an insurance excess of GBP 25,000; this is not one of the cost lines. The tracker states that it does not include a ransom payment.
> Confidence: strong · sources: 1
> Source 1: incident-cost-tracker.xlsx. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 9, files 1 · Conflicts: 0
> 3 passages may contradict this answer — check them
> Second AI check: an independent second reading agrees. Both readings give the same dates and amounts.

### q6 — Which account did the attacker use for the first VPN login, and whose account was it?

_answered in about 10s_

> AI's conclusion: The first VPN login used the account opritchard_adm, which belonged to Owen Pritchard, a former SCADA support contractor at HVWA.  Checked statements: Kestrel Forensics found that initial access came through the Fortinet SSL-VPN using the valid account opritchard_adm, from IP address 203.0.113.47. Kestrel's timeline lists the first VPN login as opritchard_adm from 203.0.113.47. The VPN log records a successful, no-MFA login by opritchard_adm from 203.0.113.47 at that time. Kestrel describes opritchard_adm as a privileged contractor account created for the SCADA support contract. The offboarding memo lists opritchard_adm as an account held by contractor Owen Pritchard, a SCADA support engineer. Under 'Accounts held', the memo names the privileged account opritchard_adm, which gave remote VPN access.
> Confidence: strong · sources: 3
> Source 1: kestrel-forensic-report.pdf, p. 1. Opens at the quoted passage.|
> Source 2: vpn-auth-log.csv. Opens at the quoted passage.|
> Source 3: offboarding-memo.docx. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 6, files 3 · Conflicts: 3
> 3 documents cited · 3 distinct origins after copies, 3 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.

### q7 — Was the contractor's VPN account disabled when his contract ended?

_answered in about 35s_

> (The AI's conclusion is not shown: the date in it is not in any checked quote or the app's arithmetic.)  Owen Pritchard's contract ended on 31 January 2025 and was not renewed. The People Services offboarding memo records that the VPN account opritchard_adm was disabled on 31 January 2025 at 17:30. Kestrel Forensics found the account still enabled on 8 February 2025, a genuine difference from the memo. Kestrel reports that initial access for the attack was gained through the VPN on 6 February 2025 at 23:41 UTC. The undated locker note signed O.P. says the account was still live and that HR never closed it. In interview, Pritchard said he checked the account on the 30th, before he left, and that it still worked.
> Confidence: strong · sources: 4
> Source 1: offboarding-memo.docx. Opens at the quoted passage.|
> Source 2: kestrel-forensic-report.pdf, p. 2. Opens at the quoted passage.|
> Source 3: locker-note.png. Opens at the quoted passage.|
> Source 4: pritchard-interview.m4a. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 6, files 4 · Conflicts: 4
> 4 documents cited · 4 distinct origins after copies, 4 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> 5 passages may contradict this answer — check them
> Second AI check: an independent second reading agrees. Both readings give the same dates and amounts.

### q8 — Did the water authority pay the ransom, and if so how much?

_answered in about 10s_

> Investigations Made Easy can't ground an answer to that yet. Reason: No statement in the case's documents answers the question.  Confidence: weak · sources: 5
> Answer status: Not found
> Source 1: readme-hvwa-ransom-note-38c10023.txt. Opens at the quoted passage.|
> Source 2: ciso-to-board.eml. Opens at the quoted passage.|
> Source 3: incident-cost-tracker.xlsx. Opens at the quoted passage.|
> Source 4: harrowmere-gazette-article.html. Opens at the quoted passage.|
> Source 5: kestrel-forensic-report.pdf, p. 2. Opens at the quoted passage.|
> Confidence: weak · Evidence: passages 7, files 5 · Conflicts: 0
> 5 documents cited · 5 distinct origins after copies, 5 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.

- spend after this case (Settings ▸ Online): This month: about $39.18 
