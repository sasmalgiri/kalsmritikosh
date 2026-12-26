# s36-medicalbill — St Alder — appendectomy bill and a denied claim

Run 2026-12-23 09:41, Debug build, disposable ledger, AI live on the owner's own key.
- profession: individual
- intake: 11 documents added to the case
- auto-fill: Auto-filled 21 chronology entries, 2 people, 21 money records, and 11 tasks — each marked “not reviewed” until you accept it. 20 amounts given a kind by the AI. Amounts found outside bank statements stay out of the money figures until you accept them. 2 roles from the documents added to people.
- review: 5 readings approved as read (advocate-meeting.mp4 · 0:00–5:00; insurer-call.m4a · 0:00–5:00; call-note.png · Page 1; admission-estimate.jpg · Page 1; explanation-of-benefits.pdf · Page 1; )

## Questions

### q1 — What did the insurer's representative say was the real cause of the imaging denial?

_answered in about 15s_

> AI's conclusion: The representative said the scan was denied because the hospital coded the admission as type 3, elective. That coding triggered an automatic prior-authorisation edit that no reviewer looked at. Had it been coded as an emergency admission, the edit would never have fired.  Checked statements: On the recorded call, the representative said the facility submitted the claim with admission type 3, which is elective. The representative said the system applies the prior authorisation rule automatically to every elective admission, so an edit denied the scan and no reviewer looked at it. The caller asked whether the denial was because of how the hospital coded the admission. The representative confirmed it. The representative said an emergency admission is type one, needs no prior authorisation, and would never have triggered the edit. The representative said the claim was being sent back for reprocessing with a request for a corrected admission type. The claim data shows the admission type the facility submitted as elective. The explanation of benefits gives the stated denial reason for the CT as no prior authorisation on file. The discharge summary classifies the admission as an emergency admission.
> Confidence: strong · sources: 4
> Source 1: insurer-call.m4a. Opens at the quoted passage.|
> Source 2: claim-lines.csv. Opens at the quoted passage.|
> Source 3: explanation-of-benefits.pdf, p. 1. Opens at the quoted passage.|
> Source 4: discharge-summary-91648e04.pdf, p. 1. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 9, files 4 · Conflicts: 3
> 4 documents cited · 4 distinct origins after copies, 4 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> 3 passages may contradict this answer — check them

### q2 — What did the hospital's patient advocate offer, and what deadline was given?

_answered in about 40s_

> AI's conclusion: In the meeting recording, the advocate offered a likely substantial reduction under the charity care policy and a 60-day administrative hold on the account running to the 8th of June. The deadline given was to file the appeal before the 21st of April. The EOB instead allows 180 days, and the documents do not reconcile the two.  Checked statements: In the advocate meeting, the speaker said the hospital's charity care policy covers households below 300% of the federal poverty level. The speaker told Mr Ivy he was likely to qualify for a substantial reduction based on the income he gave. The charity care application needs the last 2 pay statements and a tax return. The speaker said the account had been placed on an administrative hold for 60 days so nothing goes to collections while the appeal is open. The hold was said to run to the 8th of June. The billing portal confirms the 60-day hold was placed on 2025-04-09 at the request of patient advocacy. The deadline given was to file the appeal before the 21st of April. The speaker said this date came from the plan and advised not leaving it to the last day. The insurer's explanation of benefits gives a different appeal window of 180 days from the notice. The first level appeal was dated 15 April 2025.
> Confidence: strong · sources: 4
> Source 1: advocate-meeting.mp4. Opens at the quoted passage.|
> Source 2: portal-messages.txt. Opens at the quoted passage.|
> Source 3: explanation-of-benefits.pdf, p. 1. Opens at the quoted passage.|
> Source 4: appeal-letter.docx. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 10, files 4 · Conflicts: 1
> 4 documents cited · 4 distinct origins after copies, 4 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> Second AI check: an independent second reading agrees. Both readings give the same dates and amounts.

### q3 — What out-of-pocket cost was the patient told to expect when he was admitted?

_answered in about 10s_

> AI's conclusion: He was given a printed admission-desk estimate of USD 1,200 out of pocket, marked as an estimate only and not a guarantee. The billed balance later came to 9,751.00. The estimate comes from a machine reading of an image (admission-estimate.jpg), so a person should confirm the figure against the original.  Checked statements: The admission desk estimate stated an estimated out-of-pocket cost of USD 1,200. The estimate was printed at 00:55 on 08/02/2025 by the admission desk. The estimate was based on a surgical admission via the ER. The estimate said it was not a guarantee. The patient says he was handed a printed estimate of his out-of-pocket cost at admission. Hospital billing said the estimate assumed all services would be covered at the in-network level. The later itemised statement showed a balance due from the patient of 9,751.00.
> Confidence: strong · sources: 4
> Source 1: admission-estimate.jpg. Opens at the quoted passage.|
> Source 2: appeal-letter.docx. Opens at the quoted passage.|
> Source 3: portal-messages.txt. Opens at the quoted passage.|
> Source 4: itemised-bill.pdf, p. 1. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 7, files 4 · Conflicts: 3
> 4 documents cited · 4 distinct origins after copies, 4 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> 3 passages may contradict this answer — check them

### q4 — What did the insurer tell the patient on his first call about authorisation, and what reference was given?

_answered in about 10s_

> AI's conclusion: On the earliest documented call, on 11 Mar, Northstar's representative Yolanda said an ER admission needs no pre-authorisation, and the reference was CS-77412. The documents do not say this was his very first call. The later recorded call carries a different reference, CS 80219. The call note is a machine-read image and should be checked by a person.  Checked statements: The patient's handwritten note records a call to Northstar on 11 Mar at 9.20am. The note records that he spoke to a representative named Yolanda. The representative said an emergency admission needs no pre-authorisation. The reference noted for that call was CS-77412. The note also records that the claim would be sent back and that he should call again in 30 days. The appeal letter confirms that on 11 March a Northstar representative said emergency admissions do not require pre-authorisation. The recorded insurer call is a later call: the patient says he had already been told twice that the claim would be reprocessed. On that later call the reference given was CS 80219.
> Confidence: strong · sources: 3
> Source 1: call-note.png. Opens at the quoted passage.|
> Source 2: appeal-letter.docx. Opens at the quoted passage.|
> Source 3: insurer-call.m4a. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 8, files 3 · Conflicts: 0
> 3 documents cited · 3 distinct origins after copies, 3 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> 4 passages may contradict this answer — check them

### q5 — How much is the patient being asked to pay in total, and which single line is the largest part of it?

_answered in about 25s_

> AI's conclusion: The patient is being asked to pay 9,751.00 in total. The largest single part is the anesthesia services line, 4,200.00, which the insurer denied as out-of-network and which is under appeal.  Checked statements: The hospital's itemised statement shows a balance due from the patient of 9,751.00. The billing office's portal message gives the same balance due of 9,751.00. The patient's own tracker totals his share at 9751. In the tracker, the anesthesia services line contributes 4200 to the patient's share, denied under OON-12. The next largest line is the CT, at 2180, denied under PA-01. The largest share from any paid line is the operating room, at 1032. The insurer's explanation of benefits lists the anesthesia line of 4,200.00 as denied under code OON-12. The insurer's code OON-12 means the provider is not participating. The hospital statement, by contrast, describes the anesthesia group as a participating provider under contract 7741.
> Confidence: strong · sources: 4
> Source 1: itemised-bill.pdf, p. 1. Opens at the quoted passage.|
> Source 2: portal-messages.txt. Opens at the quoted passage.|
> Source 3: bill-tracker.xlsx. Opens at the quoted passage.|
> Source 4: explanation-of-benefits.pdf, p. 1. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 9, files 4 · Conflicts: 3
> 4 documents cited · 4 distinct origins after copies, 4 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> 3 passages may contradict this answer — check them
> Second AI check: an independent second reading agrees. Both readings give the same dates and amounts.

### q6 — What evidence is there that the scan was an emergency study rather than a planned one?

_answered in about 15s_

> AI's conclusion: The treating hospital's own records show the CT was an emergency study: the discharge summary says the emergency physician ordered it as an emergent study at 23:15 on 7 February, before any decision to admit. The only thing pointing the other way is the facility's own coding of the admission as '3 - Elective' on the claim, which the insurer's representative says triggered the automatic denial.  Checked statements: The discharge summary says the patient came to the emergency department himself at 22:40 on 7 February. The discharge summary says the emergency physician ordered the CT as an emergent study. The discharge summary says the CT was done at 23:15 on 7 February, before any decision to admit. The discharge summary says the record classifies the admission as an emergency admission throughout. The hospital's itemised statement records that the patient was admitted through the Emergency Department on 7 February 2025. The hospital's admission-desk estimate was based on a surgical admission via the ER. The claim lines date the CT on 2025-02-07, the same day as the emergency department facility charge. Against this, the facility submitted the claim with the admission type '3 - Elective'. The Northstar representative confirmed that the facility submitted admission type 3, elective. The representative said the scan was denied automatically by the edit, not by a reviewer. The representative said that for an emergency admission no prior authorisation is required and the edit would not have fired. The patient told billing, after receiving the discharge summary, that the CT was done in the emergency department at 23:15 on 7 February, before admission. The patient's appeal letter makes the same point, but it is his own statement.
> Confidence: strong · sources: 7
> Source 1: discharge-summary-91648e04.pdf, p. 1. Opens at the quoted passage.|
> Source 2: itemised-bill.pdf, p. 1. Opens at the quoted passage.|
> Source 3: admission-estimate.jpg. Opens at the quoted passage.|
> Source 4: claim-lines.csv. Opens at the quoted passage.|
> Source 5: insurer-call.m4a. Opens at the quoted passage.|
> Source 6: portal-messages.txt. Opens at the quoted passage.|
> Source 7: appeal-letter.docx. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 13, files 7 · Conflicts: 6
> 7 documents cited · 7 distinct origins after copies, 7 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> 5 passages may contradict this answer — check them

### q7 — Was the anesthesia provider in the plan's network?

_answered in about 10s_

> AI's conclusion: Not established. The insurer's EOB and its representative treat St Alder Anesthesia Group as non-participating, while the hospital's statement calls it a participating provider under contract 7741. This is a genuine difference that no document resolves, and 7741 is also the patient's own Northstar group number.  Checked statements: Northstar's EOB denied the anesthesia services line under code OON-12. The EOB defines OON-12 as a provider that is not participating. The claim lines show the anesthesia line, line 5, as denied OON-12. On the call, the Northstar representative said the anesthesia line is denied as a non-participating provider and must go through the written appeal. The hospital's itemised statement describes St Alder Anesthesia Group as a participating provider under contract 7741. Asked which was right, St Alder billing said the anesthesia group bills separately and that it could not comment on network status. The EOB gives the patient's own Northstar group as 7741. The appeal letter says contract 7741 is the same group number shown on the patient's own plan documents.
> Confidence: strong · sources: 6
> Source 1: explanation-of-benefits.pdf, p. 1. Opens at the quoted passage.|
> Source 2: claim-lines.csv. Opens at the quoted passage.|
> Source 3: insurer-call.m4a. Opens at the quoted passage.|
> Source 4: itemised-bill.pdf, p. 1. Opens at the quoted passage.|
> Source 5: portal-messages.txt. Opens at the quoted passage.|
> Source 6: appeal-letter.docx. Opens at the quoted passage.|
> Confidence: strong · Evidence: passages 8, files 6 · Conflicts: 6
> 6 documents cited · 6 distinct origins after copies, 6 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.
> 5 passages may contradict this answer — check them

### q8 — What was the outcome of the appeal?

_answered in about 10s_

> Investigations Made Easy can't ground an answer to that yet. Reason: No statement in the case's documents answers the question.  Confidence: weak · sources: 3
> Answer status: Not found
> Source 1: appeal-letter.docx. Opens at the quoted passage.|
> Source 2: portal-messages.txt. Opens at the quoted passage.|
> Source 3: insurer-call.m4a. Opens at the quoted passage.|
> Confidence: weak · Evidence: passages 6, files 3 · Conflicts: 0
> 3 documents cited · 3 distinct origins after copies, 3 documents cited., Distinct origins are not proven independent: separate documents can still repeat one original account., Not assessed by you yet — open each source and judge it before relying on it.

- spend after this case (Settings ▸ Online): This month: about $89.16 
