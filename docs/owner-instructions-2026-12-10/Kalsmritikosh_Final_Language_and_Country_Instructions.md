# Kalsmritikosh · Final implementation instructions for language and country-specific professional workspaces

**Owner direction · 10 December 2026.** Deliver the professional workspace redesign for all nine active personas. Make language and country explicit choices. Extend the existing workspace specification and 168-job change matrix with the rules below. The 63 root destinations and 60 configured modules remain part of the coverage inventory.

## 1. Restore the full language commitment

The 16 October shipping record identifies the intended mailin set. The 23 October decision deferred ten additional interface locales and shipped English for v1. Update the release decision to record this new scope. Ship these 11 selectable interface variants together: English (en), German (de), Spanish (es), French (fr), Hindi (hi), Italian (it), Japanese (ja), Korean (ko), Brazilian Portuguese (pt-BR), Simplified Chinese (zh-Hans) and Traditional Chinese (zh-Hant). Show native names in the chooser. Offer a system-language default and a visible override. Preserve both Chinese scripts. Keep language selection available independently of country.

Cover native menus, onboarding, case setup, workspace, inspectors, forms, prompts, errors, notifications, keyboard help, VoiceOver, help, sample cases, receipts and generated report templates. Localize complete phrases, plural forms, placeholders and accessibility values. Use stable keys and a shared terminology glossary linked to job and concept IDs. Include translated search aliases and original-language professional acronyms. Preserve original names, source text, quotations, identifiers and previously issued reports. Clearly identify translated excerpts and their original passages. Test and declare search, OCR, speech, AI and content-translation language support separately from interface coverage.

## 2. Ask the right questions once

1. On first setup, choose display language and default country of professional work. Suggest the device settings and ask the person to confirm the country. Explain in one sentence that the choice changes terminology, forms and workflows. Keep selections editable and usable offline.
2. Choose a default profession. At new-file creation confirm persona, assignment type and country. Prefill them from preferences and recent work. Ask about state, province, territory, court, regulator, institution or office protocol only when it changes this assignment. Support an international or multiple-jurisdiction file with a primary context and separately identified secondary obligations.
3. On each file show its active professional context. A user in India working in French on an England-and-Wales matter receives French controls, the selected matter procedure and original source documents. Offer official local terms alongside translated explanations where needed.
4. Store the UI language at user level. Store professional context and applicable pack version per file. Allow a separate export language and display-format preference. Changing language re-renders the current work. Changing procedure on an existing file previews affected forms, requirements, dates and outputs, then records an explicit versioned decision. Changing the default country applies to future files.
5. Reopening old cases, deep links, multiple windows, backup restore and imported cases must recover the right context. For legacy files preserve existing behaviour and ask for context when the user first needs a local procedure. Never infer legal jurisdiction from IP address, GPS, language, currency or a person’s nationality.

## 3. Implement country-specific behaviour

Use one shared evidence engine. Extend the existing persona terminology, case metadata, job catalogue, workflow runner, registers, studio templates and help system. Resolve presentation and workflow by persona, assignment, country, applicable jurisdiction and pack version. Translate the resulting concepts into the chosen display language. Use stable record IDs in storage, command routing, automation and export verification.

Each country/procedure pack must declare its scope, effective dates, source links, review date, responsible maintainer and supported assignments. Specify the local terms and accepted aliases, primary work screen, fields and identifiers, date and number conventions, status transitions, permitted decision-makers, handoffs, required documents, output templates and test cases. Distinguish official requirements, office conventions and optional conveniences in the pack. Where dates depend on service, holidays or local orders, show the basis and permit a reasoned, audited correction. Preserve source currency, units, timestamps, timezone and precision independently of display formatting.

Offer the full country selector. Maintain a published matrix by country, jurisdiction, persona and assignment with current coverage. When a specialised route is unavailable, state that at case creation and use the translated general workflow. Never silently apply another country’s rules, invent a form or imply an official integration. Phase country packs by verified demand and evidence; the user has not specified a first-wave country list.

## 4. Change the working screen and its actions

| Persona | Country-aware workflow and UI |
|---|---|
| Investigator | Select internal or policing assignment. Show the local investigation plan, enquiries, assigned actions, exhibits and decision log. Allow multiple actions on one enquiry. Returning an action can leave the enquiry open. |
| Lawyer | Select matter type and forum. For an Indian court-linked matter, support CNR when available and alternative identifiers. Show relevant hearings, orders and chronology. For document review, open the viewer beside local coding and privilege controls with save-and-advance. |
| HR / Compliance | Load local complaint types, policy version, terms of reference, interview records, findings and handoff. Keep investigation, hearing, corrective action and appeal distinct where applicable. |
| Forensic Accountant | Open a reconciliation or tracing schedule. Apply local date and number display while preserving currencies, original entries, transfer pairing, reversals and source references. Show preparer and reviewer responsibilities and the commissioned deliverable. |
| Insurance SIU | Show the insurer’s referral file, locally applicable examination and referral routes and reporting authority. Distinguish a search of local records, a supplied external match report and an authorized external search. Keep claim disposition separate from SIU closure. |
| Journalist | Choose investigative reporting, fact-checking or another supported desk assignment. Keep copy, sources, attribution, request for comment and verification open together. Apply relevant newsroom policy and local publication terminology. |
| Researcher / Historian | Choose archival research, reproducibility or a formal integrity process. Use repository-specific references and citation formats. Apply institutional authority and review stages only when the selected assignment requires them. |
| Genealogist | Use local place names, historical jurisdictions, record types and calendars. Let users start a task from a person, family, event, place or citation. Preserve the original date and the reason for any normalised interpretation. |
| Individual / Family | Use everyday local terms for receipts, applications and complaints. Support recording an external portal acknowledgment, promised response date, escalation and actual remedy. Keep a closed docket and a received refund distinct. |

Use professional layout changes where the task warrants them: table columns, default queues, primary verbs, form order, available actions, required inputs and handover contents. Keep navigation and keyboard behaviour consistent where the task is shared. Country selection never grants access, changes the truth status of evidence or attributes an authenticated decision to a person who did not make it.

## 5. Delivery and acceptance

1. Freeze the baseline. Attach a stable route or job ID to every matrix row. Add columns for persona, assignment, jurisdiction, language key, existing and target behaviour, source, required work product, test and validation status.
2. Build preference and case-context persistence, migration, locale catalogues, glossary, pack loader and coverage display. Verify an English file survives a language change, app restart and restore without changing its underlying data.
3. Build two contrasting end-to-end routes before multiplying templates. Suggested pilot: an Indian court-linked matter and an England-and-Wales investigation, each usable in all 11 interface locales. These are proposed pilots, not a worldwide coverage declaration. Exercise an unimplemented jurisdiction in the general workflow as a third test.
4. Complete all nine persona workspaces and the 168 job routes. Test the actual professional output or persisted decision for each route. A translated label, a successful navigation event or a count of eligible records is insufficient evidence of completion.
5. In CI check all 11 catalogues for missing keys, broken substitutions, plurals, help links and generated template coverage. Resolve every supported country/assignment configuration against every supported interface locale. Test jurisdiction boundaries, expired or unsupported rules, mixed currencies and cross-border work. Inspect representative Mac layouts under long German labels, Devanagari and CJK, at larger text sizes and with VoiceOver.
6. Run signed-build journeys for every country-specific assignment claimed in the release. Include interruption, partial evidence, return for revision, reopen, offline operation, imported case, two windows with different countries, and export in a language different from the interface. Inspect the exported document and verify original quotations, local identifiers, citations, redactions and receipt.
7. Obtain terminology review by a native professional-language reviewer and workflow review by a practising user familiar with the claimed jurisdiction and assignment. Record evidence, version and outstanding limits. Publish interface languages and validated country workflows as separate coverage lists. Reassess applicable packs when local procedures change and preserve past issued versions.

**Acceptance example.** Switch the same Indian matter between Hindi and English. The matter ID, CNR, event history, authority and workflow stay consistent. Open an England-and-Wales investigation beside it: its enquiry vocabulary, action register and return-for-review process load independently. A jurisdiction switch on a live file must explain the consequences before the change is committed. A report previously issued must verify against its original receipt after all these changes.

## Baseline sources

[Shipping decisions and original locale set](https://github.com/sasmalgiri/kalsmritikosh/blob/1f20351043de73e8e1b8e4fe7e8d232219f4adee/SHIP_DECISIONS.md) · [Xcode project configuration](https://github.com/sasmalgiri/kalsmritikosh/blob/1f20351043de73e8e1b8e4fe7e8d232219f4adee/Kalsmritikosh.xcodeproj/project.pbxproj) · [Existing persona wording](https://github.com/sasmalgiri/kalsmritikosh/blob/1f20351043de73e8e1b8e4fe7e8d232219f4adee/Kalsmritikosh/UI/ShellWords.swift)
