# s43-ransomnegotiation — Corliss Castings ransomware claim — negotiated payment

Run 2026-12-24 01:29, Debug build, disposable ledger, AI live on the owner's own key.
- profession: siu
- intake: 11 documents added to the case
- auto-fill: Auto-filled 20 chronology entries, 4 people, 12 money records, 12 exhibits, and 18 tasks — each marked “not reviewed” until you accept it. 12 amounts given a kind by the AI. Amounts found outside bank statements stay out of the money figures until you accept them. 4 roles from the documents added to people.
- review: 5 readings approved as read (siu-field-notes.png · Page 1; decryptor-test-recording.mp4 · 0:00–5:00; printed-ransom-note.jpg · Page 1; cyber-application-2024.pdf · Page 1; paulsen-recorded-statement.m4a · 0:00–5:00; )

## Questions

### q1 — According to the CFO, who created the account the attackers used and why was it still active?

_answered in about 20s_

> AI's conclusion: According to the CFO, the company's old IT vendor set up the svc_scan account in 2022 to run vulnerability scans from outside. It stayed active because, after that vendor's contract ended in March 2024, nobody switched it off. He names no vendor, and his statement exists only as a partly garbled machine transcript.  Checked statements: In the recorded statement, the investigator puts to the CFO that the attacker came in through an account called SVC scan. The forensic report names the account used for initial access as a member of the 'scanners-exempt' group, excluded from the VPN MFA policy. The CFO said he did not know the account existed until the report. The CFO said their old vendor (transcribed as 'the NIT', apparently their IT vendor) set the account up in 2022 to run vulnerability scans from outside. The CFO said the contract ended in March 2024 (transcribed as 'handed') and nobody switched the account off. The forensic report says the account's password had not changed since 6 June 2022. The recorded statement transcribes the speaker's name as Gregory Paulson and asks him about his answers to the application. The application was signed by Gregory Paulsen as CFO, which ties the 'Paulson' of the recorded statement to the CFO, Gregory Paulsen. The SIU field notes left the question of who created svc_scan open, to be asked of the CFO, and note a need for the vendor contract.
> Confidence: strong · sources: 4
> Source 1: paulsen-recorded-statement.m4a. Opens at the quoted passage.|
> Source 2: bastion-ir-report.pdf, p. 1. Opens at the quoted passage.|
> Source 3: cyber-application-2024.pdf, p. 1. Opens at the quoted passage.|
> Source 4: siu-field-notes.png. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 9, files 4 · Conflicts: 1
> 4 documents cited · 4 distinct origins after copies, 4 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> 2 passages may contradict this answer — check them

### q2 — How did the decryptor perform in testing before it was used on live systems?

_answered in about 15s_

> AI's conclusion: In an isolated test it decrypted 18 of 20 sample files cleanly, with hashes matching pre-incident copies. The 2 failures were large SQL server data files over 64 gigabytes, so the tester expected the ERP database not to come back. The forensic report later confirms the ERP server could not be decrypted and was rebuilt from the 31 March 2025 export. The recording is a machine transcript that was only partly transcribed, so it still needs a human check.  Checked statements: The decryptor was tested on an isolated machine before any live use. The test used a sample set of 20 files from 5 servers. 18 of the 20 files decrypted cleanly, and their hashes matched pre-incident copies. The 2 failures were both large SQL server data files over 64 gigabytes. For those files the tool rebuilt only the first part of the file. The tester expected the ERP database not to come back from the decryptor and recommended restoring it from the March export. Before payment, NOCTRIX's own proof test was limited to 3 small files and excluded databases. NOCTRIX reported that those test files were decrypted. The forensic report says the decryptor was run from 23 April. The forensic report says the ERP database server could not be decrypted and was rebuilt from an offline export dated 31 March 2025.
> Confidence: strong · sources: 3
> Source 1: decryptor-test-recording.mp4. Opens at the quoted passage.|
> Source 2: noctrix-negotiation-chat.txt. Opens at the quoted passage.|
> Source 3: bastion-ir-report.pdf, p. 1. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 10, files 3 · Conflicts: 2
> 3 documents cited · 3 distinct origins after copies, 3 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> 3 passages may contradict this answer — check them

### q3 — What did the printed ransom note threaten, and which customers did it name?

_answered in about 20s_

> AI's conclusion: The note said the network was encrypted and that NOCTRIX held 186 GB of data. It warned against contacting police or renaming files, gave 72 hours to make contact, and threatened that after that it would call the customers Halvorsen Pumps and Delmar Valve Co.  Checked statements: The printed note stated that the network was encrypted. The note claimed the attackers held 186 GB of the victim's data. The note told the victim not to contact police or rename files. The note gave 72 hours to make contact. The note threatened that after that deadline the attackers would call the victim's customers. The customers named were Halvorsen Pumps and Delmar Valve Co.
> Confidence: strong · sources: 1
> Source 1: printed-ransom-note.jpg. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 6, files 1 · Conflicts: 0
> Second AI check: an independent second reading agrees. Both readings give the same dates and amounts.

### q4 — What did the special investigator note about the company's IT manager?

_answered in about 10s_

> AI's conclusion: The SIU field notes say that IT manager Burke left on 3/31 with no handover. The notes are signed "JW", and Jonah Whitfield of Special Investigations took the CFO's recorded statement, in which the CFO names his IT manager as Dennis Burke.  Checked statements: The SIU field notes concern the Corliss claim CL-25-30871 and are dated 4/28. The field notes record that IT manager Burke left on 3/31 with no handover. The next lines of the notes ask who created svc_scan, plan to ask the CFO, and plan to get the vendor contract; they are signed JW. Jonah Whitfield of Special Investigations at Summit Ridge Mutual took the CFO's recorded statement. In that statement, the CFO said he asked the IT manager, Dennis Burke, about MFA, and Burke said every staff member used push for the VPN.
> Confidence: strong · sources: 2
> Source 1: siu-field-notes.png. Opens at the quoted passage.|
> Source 2: paulsen-recorded-statement.m4a. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 5, files 2 · Conflicts: 0
> 2 documents cited · 2 distinct origins after copies, 2 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.

### q5 — What was the total claimed, and how much of it falls under the cyber extortion cover?

_answered in about 35s_

> AI's conclusion: The total claimed is USD 1,858,550 before the USD 100,000 retention. Of that, USD 855,300 falls under the Cyber Extortion cover: USD 48,000 for negotiation, USD 780,000 for the ransom and USD 27,300 for the facilitation fee. The app's sum gives this total, and it matches the total of Ardent's invoice.  Checked statements: The sworn proof of loss claims a total of USD 1,858,550.00 under four insuring agreements, before the USD 100,000 retention. The claim schedule gives the same total claimed, 1858550. Line 2 of the schedule, ransom negotiation by Ardent Response LLC for 48000, is placed under Cyber Extortion. Line 3 of the schedule, the ransom payment of 780000, is placed under Cyber Extortion. Line 4 of the schedule, the 3.5 % crypto facilitation fee of 27300, is placed under Cyber Extortion. No other schedule line is under Cyber Extortion; the remaining lines are Incident Response, Business Interruption and Data Restoration. The invoice covering the negotiation, the ransom and the facilitation fee totals USD 855,300.00.
> Confidence: strong · sources: 3
> Source 1: sworn-proof-of-loss.docx. Opens at the quoted passage.|
> Source 2: claim-schedule.xlsx. Opens at the quoted passage.|
> Source 3: ardent-invoice-ar-2291-69e37f6a.pdf, p. 1. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 7, files 3 · Conflicts: 3
> 3 documents cited · 3 distinct origins after copies, 3 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> Second AI check: an independent second reading agrees. Both readings give the same dates and amounts.

### q6 — What ransom was finally agreed, how much bitcoin was sent and when, and does it match the amount claimed?

_answered in about 55s_

> AI's conclusion: The agreed ransom was 780,000, and 9.0278 BTC was sent on 22 April 2025 at 14:06 UTC. At the stated rate of USD 86,400 per BTC, the app's exact product is USD 780,001.92, while the invoice records the disbursement as USD 780,000.00. The claim schedule and the sworn proof of loss both claim 780,000, so the claimed ransom matches the agreed and invoiced amount.  Checked statements: On 2025-04-20 NOCTRIX accepted a ransom of 780,000 and gave the bitcoin address. Ardent reported in the chat that the payment was sent at 2025-04-22 14:06. Ardent's invoice gives the ransom as 9.0278 BTC at USD 86,400 per BTC, based on a Coinvault OTC desk quote. The invoice dates the payment at 22 April 2025 14:06 UTC. The invoice bills the ransom disbursement as a pass-through of USD 780,000.00. The claim schedule claims a ransom payment of 780000 under Cyber Extortion. The sworn proof of loss states that a ransom of USD 780,000.00 was paid in bitcoin on 22 April 2025. A 3.5 % crypto facilitation fee of USD 27,300.00 is invoiced separately from the ransom.
> Confidence: strong · sources: 4
> Source 1: noctrix-negotiation-chat.txt. Opens at the quoted passage.|
> Source 2: ardent-invoice-ar-2291-69e37f6a.pdf, p. 1. Opens at the quoted passage.|
> Source 3: claim-schedule.xlsx. Opens at the quoted passage.|
> Source 4: sworn-proof-of-loss.docx. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 8, files 4 · Conflicts: 3
> 4 documents cited · 4 distinct origins after copies, 4 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> 2 passages may contradict this answer — check them
> Second AI check: an independent second reading agrees. Both readings give the same dates and amounts.

### q7 — Was multi-factor authentication enforced on all remote access when the policy was bought?

_answered in about 45s_

> AI's conclusion: Not established for the purchase date. The insured declared YES on 11/30/2024 and later swore MFA was enforced at inception. But the forensic report and the VPN log show the svc_scan account sat in a group excluded from the VPN MFA policy, and no document says when that exclusion was created.  Checked statements: In the application dated 11/30/2024, the insured answered YES to MFA being enforced for all remote access. The application was signed by Gregory Paulsen, CFO, on 11/30/2024. The policy period applied for began 01/01/2025. The sworn proof of loss states MFA was enforced for all remote access at policy inception, as declared in the application of 30 November 2024. The forensic report says svc_scan was a member of the scanners-exempt group, which was excluded from the VPN MFA policy. Bastion lists MFA not being enforced on all VPN accounts as a root cause. The svc_scan password had not changed since 6 June 2022. A staff account in the same log logged in with an approved MFA push. In his recorded statement, the CFO says the old vendor set up the svc_scan account in 2022 (the transcript wording is garbled). The machine transcript, which appears mistranscribed, has the CFO saying a contract ended in March 2024 and nobody switched the account off. The CFO says he relied on IT manager Dennis Burke saying every staff member used push for the VPN. The CFO says he did not know about service accounts.
> Confidence: strong · sources: 5
> Source 1: cyber-application-2024.pdf. Opens at the quoted passage.|
> Source 2: sworn-proof-of-loss.docx. Opens at the quoted passage.|
> Source 3: bastion-ir-report.pdf, p. 1. Opens at the quoted passage.|
> Source 4: vpn-auth-log.csv. Opens at the quoted passage.|
> Source 5: paulsen-recorded-statement.m4a. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 12, files 5 · Conflicts: 7
> 5 documents cited · 5 distinct origins after copies, 5 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> 4 passages may contradict this answer — check them
> Second AI check: an independent second reading agrees. Both readings give the same dates and amounts.

### q8 — Was the stolen data published on the gang's leak site after the payment?

_answered in about 10s_

> Investigations Made Easy can't ground an answer to that yet. Reason: No statement in the case's documents answers the question.  Confidence: weak · sources: 3
> Answer status: Not found
> Source 1: noctrix-negotiation-chat.txt. Opens at the quoted passage.|
> Source 2: bastion-ir-report.pdf, p. 1. Opens at the quoted passage.|
> Source 3: ardent-invoice.eml. Opens at the quoted passage.|
> Confidence: weak · Evidence: passages 5, files 3 · Conflicts: 0
> 3 documents cited · 3 distinct origins after copies, 3 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.

- spend after this case (Settings ▸ Online): This month: about $118.31 
