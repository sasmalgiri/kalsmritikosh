# s16-tradesecret — Veridian v. Achterberg — VC-880 trade secret theft

Run 2026-12-23 02:38, Debug build, disposable ledger, AI live on the owner's own key.
- profession: lawyer
- intake: 11 documents added to the case
- auto-fill: Auto-filled 23 chronology entries, 7 people, 2 money records, 12 exhibits, and 13 tasks — each marked “not reviewed” until you accept it. 1 amount given a kind by the AI. Amounts found outside bank statements stay out of the money figures until you accept them. 7 roles from the documents added to people.
- review: 5 readings approved as read (signed-nda-2019.pdf · Page 1; achterberg-deposition.m4a · 0:00–5:00; usb-exhibit-label.jpg · Page 1; desk-note-achterberg.png · Page 1; hx90-launch-webinar.mp4 · 0:00–5:00; )

## Questions

### q1 — What reason did the former chemist give under oath for copying files to the USB drive?

_answered in about 20s_

> AI's conclusion: In his deposition of the 5th of November 2024, he said he copied the files because he was finishing a conference paper for the coating society meeting in Rotterdam and needed the cure data to make the figures at home. That differs from what he told a colleague in a Teams chat on the evening itself, but that chat was not under oath.  Checked statements: The recording is the continued deposition of Dr. Simon Akterberg on the 5th of November 2024; the transcript spells the name 'Akterberg' and 'Arcteberg'. He was asked why he copied files to a USB drive on the 22nd of April. He said he was finishing a conference paper for the coating society meeting in Rotterdam. He said he needed the cure data to make the figures at home. He said the paper was about biocide release in general. He said he used VC 880 numbers only as an example. He said nothing confidential would have been published. The forensic log shows the VC880 master formulation copied to the USB device on the evening of 2024-04-22. In a Teams chat that evening, not under oath, he told a colleague he was clearing out old files before the audit.
> Confidence: strong · sources: 3
> Source 1: achterberg-deposition.m4a. Opens at the quoted passage.|
> Source 2: usb-forensic-log.xlsx. Opens at the quoted passage.|
> Source 3: teams-chat-menon.txt. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 9, files 3 · Conflicts: 2
> 3 documents cited · 3 distinct origins after copies, 3 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.

### q2 — According to Halcyon's launch presentation, how long did HX-90 take to go from first lab batch to sea trials?

_answered in about 10s_

> AI's conclusion: About 14 weeks, under 4 months, according to Halcyon's CTO in the HX-90 launch webinar. The recording was only partly transcribed.  Checked statements: In the HX-90 launch webinar, Halcyon's CTO said HX-90 went from its 1st lab batch to sea trials (transcribed as "see trials") in about 14 weeks, under 4 months. The speaker introduced herself in the webinar transcript as Halcyon's Chief Technology Officer, transcribed as Ingrid Fogg. Halcyon's press release names its Chief Technology Officer as Ingrid Falk, the same role, so the two spellings refer to one person.
> Confidence: strong · sources: 2
> Source 1: hx90-launch-webinar.mp4. Opens at the quoted passage.|
> Source 2: halcyon-press-release.html. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 3, files 2 · Conflicts: 1
> 2 documents cited · 2 distinct origins after copies, 2 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.

### q3 — Where and when was the USB drive recovered?

_answered in about 15s_

> AI's conclusion: Ironbridge Forensics' exhibit label records the drive as collected on 2024-10-09 at 14:20 from a desk drawer (desk 3B) in the R&D lab at Halcyon Polymers. It is the same drive the forensic log names, because both give serial 0019E06B4C21F390.  Checked statements: The Ironbridge Forensics exhibit label records the Kingston drive with serial number 0019E06B4C21F390. The forensic log names the USB device as a Kingston DataTraveler 64 GB with the same serial, so the label and the log describe the same drive. The drive was collected on 2024-10-09 at 14:20. It was collected at Halcyon Polymers. The exact spot was a drawer at desk 3B in the R&D lab. J. Moreau collected it, with H. Okwu as witness. The label cites a court order with the same number as the matter in the forensic log. In his deposition, Achterberg said he did not remember where the drive went.
> Confidence: strong · sources: 3
> Source 1: usb-exhibit-label.jpg. Opens at the quoted passage.|
> Source 2: usb-forensic-log.xlsx. Opens at the quoted passage.|
> Source 3: achterberg-deposition.m4a. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 8, files 3 · Conflicts: 1
> 3 documents cited · 3 distinct origins after copies, 3 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> 3 passages may contradict this answer — check them

### q4 — What sign-on terms are written in the chemist's handwritten note?

_answered in about 10s_

> AI's conclusion: The desk note gives a sign-on of $40k plus 0.5% equity, with a start on 1 July as Director of Marine, under a heading naming Ingrid Falk of Halcyon. The note does not itself say who wrote it or that it is handwritten; only its file name, desk-note-achterberg.png, links it to Achterberg.  Checked statements: The desk note lists a sign-on of $40k plus 0.5% equity. The same note records a start on 1 July in a Director of Marine role. The note is headed with Ingrid Falk's name and Halcyon. The note also says to bring cure curves and batch records. The note also says not to use the work phone.
> Confidence: strong · sources: 1
> Source 1: desk-note-achterberg.png. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 5, files 1 · Conflicts: 0
> 4 passages may contradict this answer — check them

### q5 — How many files were copied to the external drive on the evening of 22 April 2024, and how much data in total?

_answered in about 60s_

> AI's conclusion: Six files were copied on the evening of 2024-04-22, between 18:44 and 18:57. Adding the log's Size (MB) column gives 126.9 MB in total. The two files copied on 2024-04-18 belong to a different session and are not counted.  Checked statements: The USB log records file sizes in megabytes (MB). The external drive is a Kingston DataTraveler 64 GB, serial 0019E06B4C21F390. The drive was connected on 2024-04-22 at 18:41. At 18:44 on 2024-04-22, VC880_master_formulation_rev7.xlsx (1.2 MB) was copied. At 18:46 on 2024-04-22, VC880_cure_curves_2023.pdf (18.6 MB) was copied. At 18:49 on 2024-04-22, VC880_pilot_batch_records.zip (96.3 MB) was copied. At 18:51 on 2024-04-22, Biocide_release_study_final.pdf (7.9 MB) was copied. At 18:54 on 2024-04-22, Customer_trial_results_Q1_2024.xlsx (2.1 MB) was copied. At 18:57 on 2024-04-22, Supplier_pricing_resins_2024.xlsx (0.8 MB) was copied. The drive was disconnected on 2024-04-22 at 19:02. The same drive was also used on 2024-04-18, a separate session that is not part of the 22 April evening.
> Confidence: strong · sources: 1
> Source 1: usb-forensic-log.xlsx. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 11, files 1 · Conflicts: 1
> 5 passages may contradict this answer — check them
> Second AI check: an independent second reading agrees. Both readings give the same dates and amounts.

### q6 — Was the formulation file he e-mailed to his personal address also copied to the USB drive?

_answered in about 10s_

> Investigations Made Easy can't ground an answer to that yet. Reason: No statement in the case's documents answers the question.  Confidence: weak · sources: 3
> Answer status: Not found
> Source 1: achterberg-to-personal.eml. Opens at the quoted passage.|
> Source 2: cease-and-desist-letter.docx. Opens at the quoted passage.|
> Source 3: usb-forensic-log.xlsx. Opens at the quoted passage.|
> Confidence: weak · Evidence: passages 5, files 3 · Conflicts: 0
> 3 documents cited · 3 distinct origins after copies, 3 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.

### q7 — For how long after he left do his confidentiality obligations last?

_answered in about 15s_

> AI's conclusion: His two agreements give different periods: three years under clause 7 of the Employment Agreement, and five years under the separate Non-Disclosure Agreement. For trade secrets, the NDA obligations last as long as they remain trade secrets. This is a scope difference between the two agreements, not a conflict. His employment ended on 10 May 2024.  Checked statements: Veridian's counsel states his employment ended on 10 May 2024. Under the Employment Agreement, the clause 7 confidentiality obligations survive termination for three years. Under the separate Confidentiality and Non-Disclosure Agreement, the obligations continue for five years after employment ends. For trade secrets, the NDA obligations continue for as long as they remain trade secrets. The NDA's trade secrets include the VC-880 and VC-650 antifouling formulations. The Employment Agreement itself required him to sign this separate NDA as well.
> Confidence: strong · sources: 3
> Source 1: cease-and-desist-letter.docx. Opens at the quoted passage.|
> Source 2: achterberg-employment-agreement.pdf, p. 1. Opens at the quoted passage.|
> Source 3: signed-nda-2019.pdf, p. 1. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 6, files 3 · Conflicts: 0
> 3 documents cited · 3 distinct origins after copies, 3 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.

### q8 — How much revenue has Halcyon earned from HX-90 sales so far?

_answered in about 10s_

> Investigations Made Easy can't ground an answer to that yet. Reason: No statement in the case's documents answers the question.  Confidence: weak · sources: 3
> Answer status: Not found
> Source 1: hx90-launch-webinar.mp4. Opens at the quoted passage.|
> Source 2: halcyon-press-release.html. Opens at the quoted passage.|
> Source 3: cease-and-desist-letter.docx. Opens at the quoted passage.|
> Confidence: weak · Evidence: passages 4, files 3 · Conflicts: 0
> 3 documents cited · 3 distinct origins after copies, 3 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.

- spend after this case (Settings ▸ Online): This month: about $58.13 
