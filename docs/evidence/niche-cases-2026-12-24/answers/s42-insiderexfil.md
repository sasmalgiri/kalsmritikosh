# s42-insiderexfil — Quillmark v. Tarrant — source code to personal cloud

Run 2026-12-24 01:13, Debug build, disposable ledger, AI live on the owner's own key.
- profession: lawyer
- intake: 11 documents added to the case
- auto-fill: Auto-filled 25 chronology entries, 4 people, 12 exhibits, and 16 tasks — each marked “not reviewed” until you accept it. 4 roles from the documents added to people.
- review: 5 readings approved as read (usb-evidence-photo.jpg · Page 1; laptop-timeline-recording.mp4 · 0:00–5:00; tarrant-exit-certification.pdf · Page 1; hr-exit-interview-note.png · Page 1; fischer-witness-interview.m4a · 0:00–5:00; )

## Questions

### q1 — What did the engineer tell a colleague about what his new employer wanted from him?

_answered in about 10s_

> AI's conclusion: According to Lena Fisher's interview, Owen told her at a 1st of October lunch that Brightfield wanted the BLDC driver stack, that they were 2 years behind on it, and that he would "bring the good stuff". Fisher said she took this to mean his knowledge. The source is a transcript of a recording that was only partly transcribed.  Checked statements: The colleague, Lena Fisher, is a firmware engineer at Quillmark and was interviewed by Marsh Ridley. Fisher said she had lunch with Owen on the 1st of October. Fisher said Owen told her he had an offer from Brightfield, which was going to double his equity. Fisher said Owen told her that Brightfield wanted the BLDC driver stack, was 2 years behind on it, and that he would bring the good stuff. Fisher said the remark made her uncomfortable. Fisher said she understood him to mean his knowledge, and she told him to be careful. Asked whether he mentioned any particular way of taking material, Fisher said no. Fisher said Owen asked her whether the DLP tool actually blocked uploads or only logged them. The HR exit-interview note records that Tarrant was joining Brightfield Autonomy.
> Confidence: strong · sources: 2
> Source 1: fischer-witness-interview.m4a. Opens at the quoted passage.|
> Source 2: hr-exit-interview-note.png. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 9, files 2 · Conflicts: 0
> 2 documents cited · 2 distinct origins after copies, 2 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.

### q2 — What happened on the laptop the night before his last day?

_answered in about 15s_

> AI's conclusion: According to the laptop-timeline recording, at 1148 p.m. Pacific on the 16th of October the QM mirror folder holding all 6 clones was removed with the SRM secure delete tool. Three minutes later, at 1151, the CloudNest client was unlinked from the personal account; the uploads had already finished, so the files in the cloud were not deleted. The recording was only partly transcribed.  Checked statements: Owen Tarrant's last day of employment was 17 October 2025. At 1148 p.m. Pacific on the 16th of October, the night before his last day, the QM mirror folder with all 6 clones was removed with the SRM secure delete tool. The next step came three minutes later, at 1151. The CloudNest client was unlinked from the personal account after the uploads had already finished, so the files in the cloud were not deleted. Because of the secure delete, the clones cannot be recovered from the laptop image. The forensic report places the clones in ~/Projects/qm-mirror/ on the laptop. The forensic examiner did not examine the personal CloudNest account, so its current contents are unknown.
> Confidence: strong · sources: 3
> Source 1: tarrant-exit-certification.pdf, p. 1. Opens at the quoted passage.|
> Source 2: laptop-timeline-recording.mp4. Opens at the quoted passage.|
> Source 3: forensic-prelim-report.pdf, p. 1. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 7, files 3 · Conflicts: 0
> 3 documents cited · 3 distinct origins after copies, 3 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> 5 passages may contradict this answer — check them

### q3 — What storage device was found with the returned laptop, and how was it marked?

_answered in about 5s_

> AI's conclusion: A 256 GB USB flash drive was found in the front pocket of the returned laptop bag. It had 'OT bkp' handwritten on it and was tagged QR-EV-0093 in sealed bag no. 448102. Its examination is still pending.  Checked statements: The item found was a 256 GB USB flash drive. The drive was found in the front pocket of the returned laptop bag. The drive carried the handwritten label 'OT bkp'. Quillmark Security tagged the drive as evidence QR-EV-0093. S. Iqbal collected the drive on 10/20/2025 at 10:15. The drive was placed in sealed bag no. 448102. The forensic report lists examination of the USB drive found in the returned laptop bag as pending.
> Confidence: strong · sources: 2
> Source 1: usb-evidence-photo.jpg. Opens at the quoted passage.|
> Source 2: forensic-prelim-report.pdf, p. 1. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 7, files 2 · Conflicts: 0
> 2 documents cited · 2 distinct origins after copies, 2 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.

### q4 — What role was he going to at the competitor, when was he to start, and what did he ask to keep?

_answered in about 10s_

> AI's conclusion: According to the HR exit-interview note, Tarrant was joining Brightfield Autonomy as Director of Firmware, starting 3 Nov. He asked to keep 'personal notebooks' and was told no; everything was to go to IT.  Checked statements: The HR exit-interview note concerns O. Tarrant. He was joining Brightfield Autonomy. His role there was to be Director of Firmware. He was to start on 3 Nov. He asked to keep 'personal notebooks'. He was told no, and that everything was to go to IT.
> Confidence: strong · sources: 1
> Source 1: hr-exit-interview-note.png. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 6, files 1 · Conflicts: 0

### q5 — How much of the cloned code was classified as a trade secret?

_answered in about 60s_

> AI's conclusion: Three of the six cloned repositories were classified as trade secrets. The repo inventory puts them at 11.5 GB of its 14 GB total. The GitForge audit log gives larger sizes for the same three repositories, and no document explains the difference.  Checked statements: The repo inventory classifies qm-bldc-driver as Restricted - Trade Secret, at 3.8 GB. The repo inventory classifies qm-motion-planner as Restricted - Trade Secret, at 5.1 GB. The repo inventory classifies qm-sim-assets as Restricted - Trade Secret, at 2.6 GB. The repo inventory classifies qm-calib-tools as Confidential, not trade secret, at 1.2 GB. The repo inventory classifies qm-hal-common as Confidential, at 0.9 GB. The repo inventory classifies qm-docs-site as Internal, at 0.4 GB. The repo inventory gives a total of 14 for all the cloned repositories. Quillmark's demand letter says three of the six repositories contain material Quillmark treats as trade secrets.
> Confidence: strong · sources: 2
> Source 1: repo-inventory.xlsx. Opens at the quoted passage.|
> Source 2: demand-letter-brightfield.docx. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 8, files 2 · Conflicts: 2
> 2 documents cited · 2 distinct origins after copies, 2 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> 5 passages may contradict this answer — check them
> Second AI check: an independent second reading agrees. Both readings give the same dates and amounts.

### q6 — Were the repositories cloned from home on 8–9 October later uploaded to his personal cloud account?

_answered in about 75s_

> (The AI's conclusion is not shown: the date in it is not in any checked quote or the app's arithmetic.)  GitForge logged full clones of the repositories from a home VPN address, starting with qm-bldc-driver at 2025-10-09T04:14:22Z. GitForge logged a full clone of qm-docs-site from the home VPN address at 2025-10-09T04:41:12Z. The forensic examiner found local clones of six GitForge repositories created on the laptop on 8 October 2025 from 21:14 PDT. CloudNest client logs on the laptop record 14.6 GB uploaded to the personal account. DLP alerted on an upload of qm-bldc-driver.zip to personal CloudNest owen-t-builds at 2025-10-10T05:32:18Z. DLP alerted on an upload of qm-motion-planner.zip to owen-t-builds at 2025-10-11T04:05:51Z. DLP alerted on an upload of qm-sim-assets.tar.gz to owen-t-builds at 2025-10-13T03:47:09Z. DLP alerted on an upload of an archive named calib+hal.zip to owen-t-builds at 2025-10-14T06:20:33Z. Quillmark's counsel asserts that Tarrant uploaded the contents of the cloned repositories to a personal cloud-storage account. The laptop timeline recording states the uploads had already finished when the CloudNest client was unlinked, so the cloud files were not deleted. The personal CloudNest account was not examined.
> Confidence: strong · sources: 5
> Source 1: gitforge-audit-log.txt. Opens at the quoted passage.|
> Source 2: forensic-prelim-report.pdf, p. 1. Opens at the quoted passage.|
> Source 3: shieldline-dlp-alerts.csv. Opens at the quoted passage.|
> Source 4: demand-letter-brightfield.docx. Opens at the quoted passage.|
> Source 5: laptop-timeline-recording.mp4. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 11, files 5 · Conflicts: 3
> 5 documents cited · 5 distinct origins after copies, 5 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> 5 passages may contradict this answer — check them
> Second AI check: the two readings differed; an AI decided from the documents (checked against every quote). The readings differ on 2025-10-08.

### q7 — Did the engineer keep or transfer any company material when he left?

_answered in about 15s_

> AI's conclusion: The records show company material sent to a personal cloud account and an external email address before he left, which contradicts his exit certification. Whether he still has it is not established: the personal cloud account was not examined, and the USB drive found in his returned laptop bag has not yet been examined.  Checked statements: In his exit certification he certified that he had not retained, copied or transferred Company Confidential Information to any personal device, account or third party. He signed the certification on his last day. The DLP log records an upload of qm-bldc-driver.zip from the company laptop to the personal CloudNest instance owen-t-builds, under the policy 'Source code to personal cloud'. The DLP log records an upload of qm-motion-planner.zip to the same personal instance. The DLP log records an upload of qm-sim-assets.tar.gz to the same personal instance. The DLP log records an upload of calib+hal.zip to the same personal instance. The DLP log records an upload of Q4-roadmap-board.pdf, carrying a Confidential label, to the same personal instance. The DLP log records an external share link created for qm-bldc-driver.zip in the personal instance. The forensic report states that the CloudNest client logs record 14.6 GB uploaded to the personal account owen-t-builds. An email from his company address was sent to an external address. That email carried the attachment bldc-gain-tables-rev9.xlsx. The email is dated 22 September 2025. The rev9 gain table carries the note 'do not ship outside Motor Control' for the wrist motor. According to the laptop timeline recording, the folder holding all 6 clones was removed with a secure delete tool the night before his last day. According to the recording, the CloudNest client was unlinked after the uploads had finished, which does not delete the files in the cloud. The forensic examiner did not examine the personal CloudNest account. At the exit interview he asked to keep 'personal notebooks' and was told no. He was told that everything should go to IT. A USB flash drive with the handwritten label 'OT bkp' was found in the returned laptop bag. Examination of that USB drive is still pending. No evidence of USB mass-storage use was found in the laptop's unified logs for October 2025. Counsel's demand letter alleges that he cloned six repositories and uploaded their contents to a personal cloud-storage account.
> Confidence: strong · sources: 9
> Source 1: tarrant-exit-certification.pdf, p. 1. Opens at the quoted passage.|
> Source 2: shieldline-dlp-alerts.csv. Opens at the quoted passage.|
> Source 3: forensic-prelim-report.pdf, p. 1. Opens at the quoted passage.|
> Source 4: fwd-gain-tables.eml. Opens at the quoted passage.|
> Source 5: bldc-gain-tables-rev9-4f345dc1.xlsx. Opens at the quoted passage.|
> Source 6: laptop-timeline-recording.mp4. Opens at the quoted passage.|
> Source 7: hr-exit-interview-note.png. Opens at the quoted passage.|
> Source 8: usb-evidence-photo.jpg. Opens at the quoted passage.|
> Source 9: demand-letter-brightfield.docx. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 22, files 9 · Conflicts: 3
> 9 documents cited · 9 distinct origins after copies, 9 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> 5 passages may contradict this answer — check them

### q8 — Has the competitor used any of the copied code in its own products?

_answered in about 10s_

> Investigations Made Easy can't ground an answer to that yet. Reason: No statement in the case's documents answers the question.  Confidence: weak · sources: 3
> Answer status: Not found
> Source 1: demand-letter-brightfield.docx. Opens at the quoted passage.|
> Source 2: forensic-prelim-report.pdf, p. 1. Opens at the quoted passage.|
> Source 3: hr-exit-interview-note.png. Opens at the quoted passage.|
> Confidence: weak · Evidence: passages 4, files 3 · Conflicts: 0
> 3 documents cited · 3 distinct origins after copies, 3 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.

- spend after this case (Settings ▸ Online): This month: about $116.43 
