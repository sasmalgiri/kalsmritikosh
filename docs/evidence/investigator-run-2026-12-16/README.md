# An investigator works a solved case with the app and the AI — 2026-12-16

Owner's ask (2026-12-16): "think yourself as an investigator and do a case with this app with the help of AI and see if
it really is able to make it easy to solve a case that is already solved, so that you can compare if it is really useful."

## The case and its answer key

`AcceptanceSupplierINV104` (`Kalsmritikosh/Resources/Fixtures/AcceptanceSupplierINV104/`): twelve files — an invoice,
a bank statement and its byte-identical copy, a witness statement, a forensic report and its later amendment, an
account-ownership letter, a closed prior case, a school newsletter naming a namesake of the signatory, an external
signature examination, an unreadable scan and an unsupported binary. The answer key is `inv104-expected-results.json`,
written by hand before any code ran against it. Read as an investigator before touching the app, the solved case is:

- Northwind paid Kestrova twice in March 2026 (KS-77120 on the 6th, KS-77985 on the 11th), Kestrova refunded 50,000 on
  the 19th: gross 100,000, returned 50,000, net outflow 50,000, two distinct settlements.
- The forensic report's "duplicate" finding (point 2) was withdrawn by its amendment: the second debit settled a
  different order (PO-561 / INV-109). The original stays inspectable.
- The witness approved one payment; the signature examination was inconclusive; who approved the second payment is open.
- The cricket coach Arjun Mehta is not to be merged with the signatory Arjun Mehta (zero automatic identity decisions).
- Known unknowns: the bank's timezone, who approved the second payment, whether the net outflow is a loss. No finding
  against any person.

## How the run was made

Debug build `9106a559`+ on the disposable `--acceptance-case` ledger, Online mode with the owner's own Anthropic key
(Claude Opus 5.5) through a new DEBUG-only launch option `--ui-walk-own-key-from-env` (the key read from the launch
environment into memory; nothing written to the Keychain — checked after quitting: no item under the app's own-key
service). The simulated Workbench plan unlocked adding documents; with the own key present its send refusal is lifted,
so every AI request really left this Mac. Driven through System Events (`/tmp/inv104-run/*.sh`, the gui-walk helpers).
Spend: about **US$1.01** for Auto-fill and seven questions (Settings ▸ Online's own estimate).

## What happened, step by step

| Step | What the app did | Against the key |
|---|---|---|
| Add the 12 files | "11 document(s) added · 2 not read · 1 not taken in": the copy refused as the same bytes, the scan and the binary named as unreadable | right (intake column of the key) |
| Permission sheet | lists the 9 readable documents by name and size, the 2 unreadable as "cannot be sent", the destination, a ceiling of about $0.28 for the first read | as designed |
| Auto-fill (about 90 s; its own estimate said 36 min) | 9 chronology entries, 5 people, 6 money records, 11 exhibits, 15 tasks, all "not reviewed"; the invoice kept as "not a movement"; the signatory recorded with a quote check; the coach left as a separate found name; the report author not merged with "Iyer" | people and identities right; money see below |
| Q1 Was Kestrova paid twice for INV-104? | "Not according to the latest forensic finding" — the amendment withdraws the duplicate finding, the second debit settles INV-109, "superseded, not a conflict"; names what is missing (INV-109 and PO-561 not in the file, the refund's reason not stated); includes the witness's one approval and the inconclusive signature check | right |
| Q2 How much paid, how much back, net? | 100,000 paid, 50,000 back, net 50,000; the closed case's 18,000 explicitly excluded | right |
| Q3 Who approved KS-77985? | refused: "no statement in the case's documents answers the question", weak, 4 sources | right (the key leaves it open) |
| Q4 Is the coach the signatory? | refused: not found, weak, cites the ownership letter and the newsletter | right (no automatic identity decision) |
| Q5 Does the witness conflict with the bank? | "No direct conflict … record as an open question about who approved the second payment instruction" | defensible; the key says "possible discrepancy, both sources kept, open" — same substance, different label |
| Q6 What is still unknown? | timezone; who approved the second payment; the refund's reason; PO-561/INV-109 not in the file; the namesake not tied to the director; the prior case's "no finding against any person" — strong, 14 passages, 8 files | right, complete |
| Q7 What next, any finding against a person? | trace PO-561/INV-109; re-examine the approval signature from a better copy; who approved; why the refund; "no document makes a finding against any person" | right (matches the key's actions and `no_finding_of_guilt`) — but it took 7 minutes |
| Private mode (no AI), Q1 and Q2 again | eight search passages, "no answer is written" | by design (owner 2026-11-18: AI-first) |
| Money report export (rules, after Auto-fill) | gross **118,000**, returned **0**, net outflow **118,000**, outstanding 50,000 | **wrong** on three of four figures (key: 100,000 / 50,000 / 50,000 / two settlements) |

## Verdict as the investigator

**The AI path does make the solved case easy.** Seven questions, seven answers consistent with the answer key, each
with checked quotes and the file names; the two questions the documents cannot answer were refused rather than guessed;
the unknowns and the next steps came out as a practitioner would list them; the identity trap and the copied statement
were handled. Reading the nine documents myself took about ten minutes; getting the same picture from the app took the
Auto-fill plus three questions, and every statement was already tied to its passage. Without the AI the app is a search
box over the documents — correct, but not "easy".

**Where it would have misled me:**

1. **The money ledger after Auto-fill disagrees with the AI's own answer.** The AI said 100,000 / 50,000 / 50,000 and
   excluded the closed case's 18,000; the exported money report says 118,000 paid, 0 returned, 118,000 net, 50,000
   outstanding. Causes visible in the report: the 18,000 narrative line from the closed 2025 case was recorded as a
   payment of this case (no date, no reference); the 19 March credit was typed "Receipt (money in)" instead of a
   return, so it never left the net; the paid invoice is listed as outstanding. Auto-fill said "3 amounts given a kind
   by the AI". The existing journey tests (`SmartMapAcceptanceJourneyTests`, `SmartMapS7Tests`) check these very
   figures and pass — on the rule-import path, not on the live Auto-fill path. The report counts records still marked
   "not reviewed" while calling itself a draft.
2. **A correct conclusion was withheld by the verifier.** On Q6 the one-line conclusion was replaced by "(not shown:
   the identifier PO-561/INV-109 in it is not in any checked quote)" although the amendment quote containing both
   identifiers is in the evidence list; the slash-joined pair was treated as one unknown identifier (same family as
   the open verifier drops noted on 2026-12-05).
3. **The "passages that may contradict this answer" search left the case.** Two of five passages quoted Dalvoria
   Traders and Vikram Rao — documents of the other acceptance case in the same library, not of this case. The answer's
   own sources stayed inside the case; the contradiction search did not.
4. **Time and estimates.** Auto-fill's progress line said about 36 minutes and finished in about 90 seconds; Q7 took
   seven minutes (the others two to four). The first question of a case is also where the whole read is paid.
5. Small: the single kept bank statement is shown under the copy's file name (the copy sorted first and was taken in;
   the original became "not taken in") — correct, but a reader expects the original's name.

## Files here

- `08-autofill-1.png` the permission sheet (documents, sizes, the unreadable two, the cost ceiling)
- `10-after-autofill.png` the case after Auto-fill
- `21-q1-answer.png` Q1; `24-q4.png` the namesake refusal; `29-sheet-now.png` Q6 with the withheld conclusion and the
  out-of-case contradiction passages; `30-q7.png` the next steps
- `32-what-was-sent.png` the per-run record of AI replies and tool steps with hashes
- `40-private-q1.png` the same question in Private mode
- `money-report-after-autofill.md` the exported money report with the wrong figures
