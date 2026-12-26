# Country workflow coverage

Generated from the procedure packs bundled with the app (`Kalsmritikosh/Investigate/CaseFile/ProcedurePacksBundled.swift`) by `ProcedurePackTests.coverageDocMatches`. Do not edit by hand.

This list is separate from the interface-language list (`docs/localization/COVERAGE.md`, `LANGUAGE_SUPPORT.md`): a case's interface language never changes its procedure.

Status words: **general** — the general workflow (no country-specific steps, forms, rules or deadlines); **pilot** — a pack built from public sources, not yet reviewed by a practitioner; **validated** — reviewed by a practitioner familiar with the jurisdiction and assignment. No combination is validated yet.

## Combinations with a procedure pack

| Country | Jurisdiction | Profession | Assignment | Status | Pack and edition |
|---|---|---|---|---|---|
| GB United Kingdom | GB-ENG | investigator | `investigator.policing` Policing investigation | pilot | gb-ew.investigation 2026.12-pilot.1 |
| GB United Kingdom | GB-WLS | investigator | `investigator.policing` Policing investigation | pilot | gb-ew.investigation 2026.12-pilot.1 |
| GB United Kingdom | GB-SCT | investigator | `investigator.policing` Policing investigation | general | — (not covered by gb-ew.investigation) |
| GB United Kingdom | GB-NIR | investigator | `investigator.policing` Policing investigation | general | — (not covered by gb-ew.investigation) |
| GB United Kingdom | GB-ENG | investigator | `investigator.internal` Internal investigation | pilot | gb-ew.investigation 2026.12-pilot.1 |
| GB United Kingdom | GB-WLS | investigator | `investigator.internal` Internal investigation | pilot | gb-ew.investigation 2026.12-pilot.1 |
| GB United Kingdom | GB-SCT | investigator | `investigator.internal` Internal investigation | general | — (not covered by gb-ew.investigation) |
| GB United Kingdom | GB-NIR | investigator | `investigator.internal` Internal investigation | general | — (not covered by gb-ew.investigation) |
| IN India | (whole country) | lawyer | `lawyer.litigation` Litigation | pilot | in.court-linked-matter 2026.12-pilot.1 |

## Everything else: general

Every other country (the full ISO 3166-1 list, 261 countries and territories), "International or several countries", and every jurisdiction below is **general** for each profession and assignment listed here. A case shows "General workflow — no country-specific procedure for <country> / <assignment>" on its context line and at creation.

| Profession | Assignment | Countries with a pack | All other countries |
|---|---|---|---|
| investigator | `investigator.internal` Internal investigation | GB (GB-ENG, GB-WLS) — pilot | general |
| investigator | `investigator.incident` Internal incident with remediation | — | general |
| investigator | `investigator.policing` Policing investigation | GB (GB-ENG, GB-WLS) — pilot | general |
| lawyer | `lawyer.litigation` Litigation | IN — pilot | general |
| lawyer | `lawyer.documentReview` Document review | — | general |
| lawyer | `lawyer.contractReview` Contract review | — | general |
| lawyer | `lawyer.advisory` Advice | — | general |
| compliance | `compliance.complaintInvestigation` Complaint or grievance investigation | — | general |
| compliance | `compliance.disciplinary` Disciplinary investigation | — | general |
| compliance | `compliance.policyBreach` Policy breach | — | general |
| compliance | `compliance.hearing` Hearing | — | general |
| compliance | `compliance.appeal` Appeal | — | general |
| compliance | `compliance.complianceReview` Specialist compliance review | — | general |
| compliance | `compliance.endorsementReview` Endorsement and disclosure review | — | general |
| forensicAccountant | `forensicAccountant.investigativeAccounting` Investigative accounting | — | general |
| forensicAccountant | `forensicAccountant.damagesAnalysis` Damages analysis | — | general |
| forensicAccountant | `forensicAccountant.expertEngagement` Expert engagement | — | general |
| siu | `siu.referralTriage` Referral triage | — | general |
| siu | `siu.investigation` SIU investigation | — | general |
| siu | `siu.formalExamination` Formal examination | — | general |
| journalist | `journalist.investigativeReporting` Investigative reporting | — | general |
| journalist | `journalist.factChecking` Fact-checking | — | general |
| journalist | `journalist.dataReporting` Data reporting | — | general |
| researcher | `researcher.archival` Archival or historical research | — | general |
| researcher | `researcher.reproducibility` Reproducibility study | — | general |
| researcher | `researcher.researchIntegrity` Research integrity proceeding | — | general |
| genealogist | `genealogist.identity` Identity question | — | general |
| genealogist | `genealogist.relationship` Relationship question | — | general |
| genealogist | `genealogist.event` Event question | — | general |
| individual | `individual.dispute` My own dispute | — | general |
| individual | `individual.refund` Get a refund | — | general |
| individual | `individual.application` Track an application | — | general |
| individual | `individual.propertyPapers` Organise property papers | — | general |
| individual | `individual.emergencyBinder` Prepare an emergency binder | — | general |
| contentCreator | `contentCreator.researchPiece` Research for a piece | — | general |
| contentCreator | `contentCreator.factCheck` Fact-check a piece | — | general |

## Packs

### England and Wales — investigation with enquiries and actions — `gb-ew.investigation` edition 2026.12-pilot.1

- Status: pilot (Pilot — not yet reviewed by a practitioner)
- Effective from Dec 10, 2026; review due Jun 30, 2027; maintainer: Investigations Made Easy — product owner (practitioner review to be arranged)
- Rules: 2 official requirement, 3 office convention, 1 optional convenience
- Sources:
  - College of Policing — Conducting effective investigations — <https://www.college.police.uk/guidance/conducting-effective-investigations/understanding-process-your-role-and-obligations>
  - Criminal Procedure and Investigations Act 1996 and its Code of Practice — <https://www.legislation.gov.uk/ukpga/1996/25/contents>
  - Acas — guidance on workplace investigations — <https://www.acas.org.uk/>

### India — court-linked matter — `in.court-linked-matter` edition 2026.12-pilot.1

- Status: pilot (Pilot — not yet reviewed by a practitioner)
- Effective from Dec 10, 2026; review due Jun 30, 2027; maintainer: Investigations Made Easy — product owner (practitioner review to be arranged)
- Rules: 1 official requirement, 2 office convention, 1 optional convenience
- Sources:
  - eCourts Services, Government of India (CNR, case status, cause lists, orders) — <https://services.ecourts.gov.in/>
  - e-Committee, Supreme Court of India (eCourts project) — <https://ecommitteesci.gov.in/>
  - India Code (the Limitation Act, 1963, the Code of Civil Procedure, 1908 and other statutes) — <https://www.indiacode.nic.in/>

