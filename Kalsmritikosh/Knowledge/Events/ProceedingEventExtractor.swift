//
//  ProceedingEventExtractor.swift
//  Kalsmritikosh
//
//  The steps of a proceeding against a person, as the documents report them: charged, arrested,
//  pleaded guilty, convicted, acquitted, sentenced, pardoned, released.
//
//  FOUND BY THE CLOSED-CASE SIMULATION, 2026-10-26. 200 finished federal prosecutions, each followed
//  across the Justice Department's own releases (charged → pleaded → sentenced): "When was Christi
//  Machala sentenced?", "Did she plead guilty?", "Give me the timeline of the case against her"
//  were answered 0–2% of the time — the release came back as a passage, because nothing in the
//  ledger held "this person, this step, this day". The incident and milestone extractors know
//  accidents and patent filings, not the steps of a case.
//
//  A sentence names the person (full name or surname) and a step in the past tense ("was
//  sentenced", "pleaded guilty", "was convicted by a jury"); future and conditional wording
//  ("is scheduled to be sentenced", "faces up to 20 years", "agreed to plead") is not a step.
//  The day is the one the sentence states ("on March 3, 2015"), or — for "today" / "yesterday" —
//  the day the document itself prints at its head (a release's "FOR IMMEDIATE RELEASE Thursday,
//  September 24, 2015"). With neither, the step is kept undated: the document's file date is never
//  substituted.
//
//  Deterministic, offline, pure.
//

import Foundation

public nonisolated enum ProceedingEventExtractor {

    public enum Step: String, Sendable, CaseIterable {
        case charged, arrested, arraigned, pleaded, convicted, acquitted, sentenced, pardoned, released

        /// How the step reads in an answer.
        public var phrase: String {
            switch self {
            case .charged: return "charged"
            case .arrested: return "arrested"
            case .arraigned: return "arraigned"
            case .pleaded: return "pleaded guilty"
            case .convicted: return "convicted"
            case .acquitted: return "acquitted"
            case .sentenced: return "sentenced"
            case .pardoned: return "pardoned"
            case .released: return "released"
            }
        }

        /// Past-tense wording that reports the step. Matched case-insensitively.
        public var pattern: String {
            switch self {
            // "charged in a criminal complaint", "charged by a superseding indictment" (held-out chronology 13, 2026-10-30).
            // "announced today the Indictment of Mark Pullyblank, 52, …" (ho19 adjudication N).
            case .charged: return #"\b(?:was|were|has been|have been|been) (?:arrested and )?(?:indicted|charged)\b|\bthe (?:unsealing of the )?(?:indictment|arrest and indictment) of\b|\barrested and charged\b|\b(?:indicted|charged) (?:by|in) (?:a|an|the) (?:(?:federal|criminal|superseding|sealed|one-count|two-count|\d+-count) )*(?:grand jury|indictment|complaint|information)\b|\ba (?:federal )?grand jury (?:returned|handed up) an indictment\b|\b(?:indictment|complaint|information)\b[^.]{0,80}\bcharg(?:es|ed|ing)\b"#
            case .arrested: return #"\b(?:was|were|has been) arrested\b"#
            // "made his initial appearance Monday on a federal charge" is the arraignment-stage step.
            case .arraigned: return #"\b(?:was|were) arraigned\b|\bmade (?:his|her|their|an) initial (?:court )?appearance\b"#
            // "entered a guilty plea to the charge", "entered a plea of guilty" (held-out chronology 10, 2026-10-29).
            // "Patel plead guilty" (a common misspelling) and "… after pleading guilty to …" (ho14 adjudication D/F).
            case .pleaded: return #"\b(?:pleaded|pled|pleads|plead) guilty\b|\b(?:after|upon|following) pleading guilty\b|\bentered (?:a |his |her )?(?:guilty plea|plea of guilty)\b"#
            // "A federal jury in Fresno today found Adam Alan Henry, 39, of Turlock, guilty of …" (held-out chronology 10).
            // "A federal jury delivered a guilty verdict yesterday against X … for …" (ho17 adjudication A).
            case .convicted: return #"\b(?:was|were|has been) (?:(?:each|both|also|all) )?(?:convicted|found guilty)\b|\bguilty verdicts?\b[^.]{0,30}?\bagainst\b|\bjury (?:convicted|found)\b|\bjury\b[^.]{0,40}?\bconvicted\b|\bjury\b[^.]{0,40}?\bfound\b[^.]{0,80}?\bguilty\b"#
            case .acquitted: return #"\b(?:was|were) acquitted\b|\bfound not guilty\b"#
            case .sentenced: return #"\b(?:was|were|has been|been) sentenced\b|\bsentenced\b.{0,200}?\bto\s+(?:serve\s+|spend\s+)?(?:an?\s+(?:total|term|period)\s+of\s+)?(?:\d|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|fifteen|twenty|thirty|life|time served|probation)"#
            case .pardoned: return #"\b(?:was|were|has been) pardoned\b|\bgranted (?:a|him a|her a) pardon\b"#
            case .released: return #"\b(?:was|were) released from (?:prison|custody)\b"#
            }
        }
    }

    public struct Finding: Sendable, Equatable {
        public let step: Step
        /// The day the step happened, as the document states it (nil: the document gives none).
        public let day: DateComponents?
        /// True when the day was read from "today"/"yesterday" against the document's printed date.
        public let dayFromPrintedDate: Bool
        /// The sentence that reports the step, verbatim.
        public let sentence: String
        /// "to 48 months in federal prison …" — what a sentencing sentence imposes.
        public let detail: String?
        /// The date the document itself prints (the day it reports the step), when it prints one.
        public var reportedOn: DateComponents? = nil
    }

    /// Words that make a sentence about the future or a possibility, not a step taken.
    // "the joint recommendation … is for Bynum to be sentenced to 16 years" (ho16 adjudication F).
    static let notYet = #"(?i)\b(?:to be sentenced|scheduled to|will be|faces?|facing|could|would|may(?!\s+\d)|might|agreed to|expected to|is set to|set for|awaiting|faces up to|maximum|up to \d+ years)\b"#

    /// The steps the text reports for `person` (the name as asked), earliest first, one per step and day.
    public static func findings(in text: String, person: String) -> [Finding] {
        let tokens = nameTokens(person)
        guard let surname = tokens.last, tokens.count >= 2 else { return [] }
        let lower = text.lowercased()
        // The document must name the person in full (all of the asked tokens near each other).
        guard mentionsFully(lower, tokens: tokens) else { return [] }
        // P4 (real-case evaluation 2026-11-03): the judge, the prosecutors, the agents, defence counsel,
        // victims and witnesses take no step of the case — "John Michael Vazquez convicted", "Michael
        // DiGiacomo pleaded guilty" were the defendants' steps read onto the officials who announced them.
        if let role = ProceedingRoleClassifier.role(of: person, in: text), role.takesNoSteps { return [] }
        let printed = printedDate(in: text)
        // "Christi Romano, aka Christi Machala" — later sentences call the person by either name.
        var surnames: Set<String> = [surname]
        if let re = try? NSRegularExpression(pattern: #"\b([a-z]+(?: [a-z]\.?)? [a-z'\-]+),? (?:aka|a/k/a|also known as|formerly known as|née) ([a-z]+(?: [a-z]\.?)? [a-z'\-]+)\b"#) {
            let ns = lower as NSString
            for m in re.matches(in: lower, range: NSRange(location: 0, length: ns.length)) {
                let a = ns.substring(with: m.range(at: 1)), b = ns.substring(with: m.range(at: 2))
                let asked = tokens.joined(separator: " ")
                if a.hasSuffix(surname) || a == asked, let s = nameTokens(b).last { surnames.insert(s) }
                if b.hasSuffix(surname) || b == asked, let s = nameTokens(a).last { surnames.insert(s) }
            }
        }
        var out: [Finding] = []
        var seen = Set<String>()
        let all = sentences(of: text)
        // "A Florida man was sentenced today to one year …" — the lead names the person a sentence or
        // two later. In a document about one defendant (one "Name, 41," introduction at most), the
        // descriptive lead is about the person asked.
        let introductionPattern = try? NSRegularExpression(pattern: #"\b[A-Z][a-z]+(?: [A-Z]\.?| [A-Z][a-z]+){0,2} [A-Z][a-zA-Z'\-]+, (?:a\s)?\d{2},"#)
        let introductionMatches = introductionPattern?.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length)) ?? []
        let introductions = introductionMatches.count
        // "An Illinois woman was sentenced to 21 months …" in a release that also introduces two
        // co-defendants: the singular lead is about the person introduced FIRST (held-out chronology 12).
        let firstIntroducedIsAsked = introductionMatches.first.map { m in
            mentionsFully(((text as NSString).substring(with: m.range)).lowercased(), tokens: tokens) } ?? false
        var descriptiveLead: Int?
        // "Baltimore, Maryland – Today, a recidivist sex offender pled guilty …" (ho16 adjudication K).
        // One introduced person who is not the asked one is that lead's subject (P4: the judge named
        // three sentences after "A Camden County man was sentenced" is not the man).
        if introductions == 0 || firstIntroducedIsAsked, let i = all.firstIndex(where: { $0.range(of: #"^(?:[A-Z][A-Za-z.,' ]{2,40}\s[–—-]\s*)?(?:(?:Today|Yesterday|Earlier today),\s+(?=[at]))?(?:An?|The|an?|the)\s(?:[A-Za-z.\-]+,?\s){0,6}(?:man|woman|offender|resident|officer|official|doctor|physician|businessman|businesswoman|executive|attorney|lawyer|felon|defendant|employee|manager|teen|teenager|person|nurse|pharmacist|owner|operator|agent|leader|head|founder|president|chief|director|member|ringleader|pastor|teacher|contractor|banker|broker|accountant|preparer|trafficker|dealer|smuggler|hacker|citizen|national|immigrant|veteran|inmate|felon|deputy|pilot|sheriff|trooper|detective|sergeant|lieutenant|guard|soldier|marine|sailor|student|priest|coach|driver|worker|clerk|dentist|chiropractor|therapist|engineer|analyst|consultant|adviser|advisor|investor|developer|landlord|mayor|councilman|councilwoman|legislator|bookkeeper|administrator|cashier|teller|courier|mechanic|rancher|farmer|veterinarian|firefighter|paramedic|technician|salesman|saleswoman|realtor|fugitive|gang member|businessperson|couple)\b"#, options: .regularExpression) != nil }),
           i < 8, all[i..<min(all.count, i + 4)].contains(where: { mentionsFully($0.lowercased(), tokens: tokens) }) {
            descriptiveLead = i
        }
        // "U.S. District Judge Henry E. Autrey on Wednesday sentenced a man who provided the drugs …" (ho19
        // adjudication K): the judge is the subject, the defendant the descriptive object.
        if descriptiveLead == nil, introductions == 0 || firstIntroducedIsAsked,
           let i = all.prefix(8).firstIndex(where: { $0.range(of: #"^(?:[A-Z][A-Za-z.,' ]{2,40}\s[–—-]\s*)?(?:(?:U\.S\.|Chief|Senior|Federal)\s+)*(?:District\s+|Magistrate\s+|Circuit\s+)?Judge\s+(?:[A-Z][\w.'’-]*\s+){1,4}(?:(?:on\s+)?(?:Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday|today|yesterday)\s+)?(?:sentenced|convicted|found)\s+(?:an?|the)\s+(?:[A-Za-z.\-]+,?\s){0,5}(?:man|woman|resident|defendant|dealer|felon|offender|trafficker|doctor|officer|executive|teen|teenager|person)\b"#, options: .regularExpression) != nil }),
           all[i..<min(all.count, i + 4)].contains(where: { mentionsFully($0.lowercased(), tokens: tokens) }) {
            descriptiveLead = i
        }
        // "Two Florida women pleaded guilty today …" followed by "Analay Rico, 37, … and Daylen Diaz,
        // 44, …": a plural lead is about each defendant the next sentences introduce.
        // "A jury convicted three people of …" is a plural lead too (held-out chronology 11, 2026-10-30).
        if descriptiveLead == nil,
           let i = all.prefix(8).firstIndex(where: { $0.range(of: #"^(?:[A-Z][A-Za-z.,' ]{2,40}\s[–—-]\s*)?(?:(?:A|The) (?:federal )?jury (?:convicted|found|acquitted) )?(?:Two|Three|Four|Five|Six|Seven|Eight|Nine|Ten|two|three|four|five|six|seven|eight|nine|ten|\d{1,2})\s(?:[A-Za-z\-]+,?\s){0,6}(?:men|women|residents|people|individuals|defendants|officers|officials|executives|employees|doctors|physicians|nurses|members|brothers|sisters|siblings|nationals|citizens|leaders|owners|operators)\b"#, options: .regularExpression) != nil }),
           all[(i + 1)..<min(all.count, i + 4)].contains(where: { mentionsFully($0.lowercased(), tokens: tokens) }) {
            descriptiveLead = i
        }
        // "She pleaded guilty on April 30, 2013." — in a release about one defendant, a sentence whose
        // subject is "He"/"She" and whose verb is a court step is about that defendant (held-out
        // chronology 9 review, 2026-10-28). "He sentenced Smith …" (the judge) does not match.
        var leads = Set([descriptiveLead].compactMap { $0 })
        // P4: "He"/"She"/"The defendant" is the one defendant — the person introduced, when one is.
        if introductions == 0 || (introductions == 1 && firstIntroducedIsAsked) {
            // "The defendant pleaded guilty to wire fraud." names the one defendant too (held-out chronology 10).
            for (i, sentence) in all.enumerated()
            where sentence.range(of: #"^\W*(?:(?:In|On|During)\s+[^,.]{3,40},\s*)?(?:He|She|[Tt]he defendant)\s+(?:was|were|has|had|is|pleaded|pled|pleads|entered|later|then|also|previously)\b"#, options: .regularExpression) != nil {
                leads.insert(i)
            }
        }
        for (index, sentence) in all.enumerated() {
            let s = sentence.lowercased()
            guard leads.contains(index) || surnames.contains(where: { s.range(of: #"\b"# + NSRegularExpression.escapedPattern(for: $0) + #"\b"#, options: .regularExpression) != nil }) else { continue }
            // Where the person is named in the sentence (by any of their surnames, or the descriptive lead).
            // A surname right after a DIFFERENT given name is someone else ("The brother, Charles Stanley,
            // … was sentenced" is not David Stanley's sentence — closed-case simulation 2026-10-26).
            let named = surnames.flatMap { surname -> [Range<String.Index>] in
                guard let re = try? NSRegularExpression(pattern: #"\b"# + NSRegularExpression.escapedPattern(for: surname) + #"\b"#) else { return [] }
                let ns = s as NSString
                return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).compactMap { m -> Range<String.Index>? in
                    guard let r = Range(m.range, in: s) else { return nil }
                    if sentence.count == s.count, Self.namesSomeoneElse(sentence, at: m.range, asked: tokens) { return nil }
                    return r
                }
            }
            if !leads.contains(index), named.isEmpty { continue }
            for step in Step.allCases {
                guard let r = s.range(of: step.pattern, options: .regularExpression) else { continue }
                // "pleaded guilty … to an information charging him with …" reports the plea; the charge is
                // background, not a charging event on this sentence's day — unless the day is stated for it.
                if step == .charged,
                   [Step.pleaded, .convicted, .sentenced, .arraigned].contains(where: { s.range(of: $0.pattern, options: .regularExpression) != nil }),
                   s.range(of: #"\b(?:charged|indicted|indictment|complaint|information)\b[^.]{0,60}\bon\s+(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?\s+\d"#, options: .regularExpression) == nil {
                    continue
                }
                // The step is the person's when they are named before it ("Romano … was sentenced"), or
                // right after it ("sentenced Kalomi Kambui, 41, to 18 months") — not when the name only
                // follows it in an attribution ("… was sentenced today, announced U.S. Attorney Peter F. Neronha").
                if !leads.contains(index) {
                    // "Steed's co-defendant Upchurch was sentenced …" — the step is the other person's.
                    let before = named.contains { m in
                        guard m.lowerBound < r.lowerBound else { return false }
                        let between = s[m.upperBound..<r.lowerBound]
                        // "Tavares’ conspirators, Yanira Abreu … were sentenced": the people the possessive
                        // names took the step, not the person (ho18 adjudication P).
                        if between.range(of: #"^['’]s?\s+(?:\w+\s+){0,2}?(?:co-?conspirators?|conspirators?|co-?defendants?|accomplices?|associates?|partners?|wife|husband|brother|sister|son|daughter|father|mother|employees?|company|attorneys?|lawyers?)\b"#,
                                         options: .regularExpression) != nil { return false }
                        // "Steed and her co-defendant Upchurch were sentenced" is both of them.
                        if s[r].hasPrefix("were") { return true }
                        return between.range(of: #"\b(?:co-?defendants?|co-?conspirators?|conspirators?|associates?|accomplices?|partners?|wife|husband|brother|sister|son|daughter|father|mother)\b"#,
                                             options: .regularExpression) == nil
                    }
                    let rightAfter = named.contains { $0.lowerBound >= r.lowerBound && s.distance(from: r.lowerBound, to: $0.lowerBound) <= 60 }
                        // "… unsealed today, charging James Gregory Glick, Guy R. Miller, Shawn C. Simon and William
                        // Jamey Thompson with …": every name of the list right after the step is charged (P4: the
                        // later names lay beyond 60 characters, and "no charging document on file" was raised for them).
                        || named.contains { m in
                            guard m.lowerBound >= r.upperBound, sentence.count == s.count else { return false }
                            let from = sentence.index(sentence.startIndex, offsetBy: s.distance(from: s.startIndex, to: r.upperBound))
                            let to = sentence.index(sentence.startIndex, offsetBy: s.distance(from: s.startIndex, to: m.lowerBound))
                            return Self.isNameList(String(sentence[from..<to]))
                        }
                    guard before || rightAfter else { continue }
                }
                // A future or conditional clause right around the step is not the step.
                let window = String(s[s.index(r.lowerBound, offsetBy: -min(40, s.distance(from: s.startIndex, to: r.lowerBound)))..<r.upperBound])
                if window.range(of: notYet, options: .regularExpression) != nil { continue }
                // A prior record ("had been previously convicted in 2007 … for which he was sentenced to
                // 12 to 15 months") is background, not a step of this case (held-out chronology 11).
                if step == .convicted || step == .sentenced,
                   s.range(of: #"\bpreviously (?:been )?convicted\b|\bconvicted previously\b|\bprior (?:felony )?convictions?\b|\bwas on (?:probation|parole)\b"#, options: .regularExpression) != nil { continue }
                if step == .pleaded, s.range(of: #"\bnot guilty\b"#, options: .regularExpression) != nil { continue }
                // "He was arrested in March of 1998 … and sentenced to two years" in a 2015 release: a sentence
                // whose only years lie ten or more years before the release is the person's earlier record,
                // not a step of this case (ho18 adjudication A). A later release restating this case's own
                // sentence (a pardon, an appeal) states it unconditionally and is kept when it says "this case"
                // or names the release's own matter; a decade is the margin that keeps such restatements.
                if step == .sentenced || step == .convicted, let py = printed?.year {
                    let years = s.matches(of: /\b(19|20)\d\d\b/).compactMap { Int(String(s[$0.range])) }
                    if !years.isEmpty, years.allSatisfy({ $0 <= py - 10 }),
                       s.range(of: #"\b(?:pardon\w*|commut\w*|appeal\w*|this case)\b"#, options: .regularExpression) == nil { continue }
                }
                // The step's day is read after its VERB: in "Judge Baker sentenced Harris, who pleaded guilty …
                // on October 10, 2017, to 33 months" the date lies inside the sentencing pattern but belongs to
                // the relative clause's plea (ho18 adjudication B).
                let verbEnd = s[r].range(of: #"\b(?:sentenced|pleaded|pled|pleads|pleading|convicted|found guilty|charged|indicted|arrested|arraigned|acquitted|pardoned|released|verdicts?)\b"#, options: .regularExpression)
                    .map { s.distance(from: s.startIndex, to: $0.upperBound) } ?? s.distance(from: s.startIndex, to: r.upperBound)
                var (day, relative) = stepDay(sentence, printed: printed, stepEnd: verbEnd)
                // "was sentenced today … after pleading guilty in March": the participle reports an EARLIER
                // plea; the sentence's own day is the sentencing's (ho14 adjudication D). Undated unless the
                // plea carries its own explicit date right after it.
                if step == .pleaded, String(s[r]).range(of: #"pleading guilty"#, options: .regularExpression) != nil,
                   String(s[r.upperBound...]).range(of: #"^[^.]{0,60}?\bon\s+"# + monthPattern, options: [.regularExpression, .caseInsensitive]) == nil {
                    day = nil; relative = false
                }
                // One per step and day; undated mentions are kept apart (the one that states the offence may come second).
                let key = step.rawValue + "|" + (day.map { "\($0.year ?? 0)-\($0.month ?? 0)-\($0.day ?? 0)" } ?? "?" + String(sentence.prefix(60)))
                let finding = Finding(step: step, day: day, dayFromPrintedDate: relative, sentence: sentence.trimmingCharacters(in: .whitespacesAndNewlines),
                                      detail: step == .sentenced ? sentenceDetail(sentence) : nil, reportedOn: printed)
                guard seen.insert(key).inserted else {
                    // The same step on the same day again: the sentence that states the term ("… was
                    // sentenced yesterday to 20 months …") replaces a lead that only says it happened
                    // (held-out chronology 12, 2026-10-30).
                    if finding.detail != nil, let i = out.firstIndex(where: { $0.step == step && $0.detail == nil && $0.day == day }) { out[i] = finding }
                    continue
                }
                out.append(finding)
            }
        }
        // A release's headline states its step ("Man Arrested for Possession …") while its lead only
        // says what happened in court that day ("Kenneth James … made his initial appearance"): the
        // step is reported on the document's printed date, undated in itself.
        // "Charlotte Man Sentenced …" over Marko's sentencing, where Paul is one of three co-defendants "awaiting
        // sentencing": the headline is about the release's own subject (ho18 adjudication P).
        let awaits = all.contains { sentence in
            let l = sentence.lowercased()
            return surnames.contains(where: { l.range(of: #"\b"# + NSRegularExpression.escapedPattern(for: $0) + #"\b"#, options: .regularExpression) != nil })
                && l.range(of: #"\b(?:awaiting|awaits|pending) sentencing\b|\bscheduled to be sentenced\b|\bwill be sentenced\b"#, options: .regularExpression) != nil
        }
        if let title = headline(of: text), mentionsFully(String(lower.prefix(1500)), tokens: tokens),
           introductions <= 1 || firstIntroducedIsAsked {
            let t = title.lowercased()
            let headlineSteps: [(String, Step)] = [("sentenced", .sentenced), ("pleads guilty", .pleaded), ("pleaded guilty", .pleaded),
                                                   ("convicted", .convicted), ("found guilty", .convicted), ("indicted", .charged),
                                                   ("charged", .charged), ("arrested", .arrested), ("acquitted", .acquitted), ("pardoned", .pardoned)]
            if let step = headlineSteps.first(where: { t.range(of: #"\b"# + $0.0 + #"\b"#, options: .regularExpression) != nil })?.1,
               !(step == .sentenced && awaits) {
                // "Owner … Sentenced to 113 Months in Prison" — the headline's term, when no sentence
                // in the body states one for this person.
                let detail = step == .sentenced ? sentenceDetail(title) : nil
                let bodyHasStep = out.contains(where: { $0.step == step })
                let bodyHasTerm = out.contains(where: { $0.step == .sentenced && $0.detail != nil })
                // A headline that names one court outcome while the body reports a different one on
                // the release's own day ("… Man Sentenced …" over "pleaded guilty yesterday" — a
                // mis-titled release, held-out chronology 9, 2026-10-29) is not a second step: the
                // body's dated report of that day wins over the title.
                let outcomes: Set<Step> = [.pleaded, .convicted, .sentenced, .acquitted]
                let bodyReportsAnotherOutcomeThatDay = outcomes.contains(step)
                    && out.contains { outcomes.contains($0.step) && $0.step != step && $0.dayFromPrintedDate }
                if bodyReportsAnotherOutcomeThatDay { /* keep the body's account */ }
                else if !bodyHasStep || (detail != nil && !bodyHasTerm) {
                    out.append(Finding(step: step, day: nil, dayFromPrintedDate: false, sentence: title, detail: detail, reportedOn: printed))
                }
            }
        }
        // ho15 adjudication H: in one release a charge, arrest, arraignment, plea or conviction cannot come
        // after that release's sentencing, nor after the release itself — such a day is a misreading and
        // the step keeps its sentence but loses the day.
        let cal = Self.dayCalendar
        func dateOf(_ d: DateComponents?) -> Date? { d.flatMap { cal.date(from: $0) } }
        let sentencedDay = out.filter { $0.step == .sentenced }.compactMap { dateOf($0.day) }.min()
        let printedDay = dateOf(printed).map { $0.addingTimeInterval(86_400) }
        out = out.map { f in
            guard [.charged, .arrested, .arraigned, .pleaded, .convicted].contains(f.step), let d = dateOf(f.day) else { return f }
            if let s = sentencedDay, d > s { return Finding(step: f.step, day: nil, dayFromPrintedDate: false, sentence: f.sentence, detail: f.detail, reportedOn: f.reportedOn) }
            if let p = printedDay, d > p { return Finding(step: f.step, day: nil, dayFromPrintedDate: false, sentence: f.sentence, detail: f.detail, reportedOn: f.reportedOn) }
            return f
        }
        // P4 (real-case evaluation 2026-11-03, D6): "Two men … were convicted …, U.S. Attorney … announced
        // today" over "… were each convicted on Oct. 21, 2022": the announcement's day is not the step's —
        // when the document states the step's own day, the announcement-dated reading of it goes.
        let announced = #"(?i)\b(?:announced|said|stated|reported)\s+today\b|\btoday\s+announced\b"#
        out = out.filter { f in
            guard f.dayFromPrintedDate, f.sentence.range(of: announced, options: .regularExpression) != nil else { return true }
            return !out.contains { $0.step == f.step && !$0.dayFromPrintedDate && $0.day != nil && $0.day != f.day }
        }
        return out.sorted { order($0) < order($1) }
    }

    /// The document's headline: the first line of four or more words near its head that is not an
    /// organisation line, a release line or a date.
    static func headline(of text: String) -> String? {
        for raw in text.components(separatedBy: .newlines).prefix(14) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            let words = line.split(separator: " ").count
            // An organisation line ("Criminal Division", "Office of Public Affairs") is short; a headline
            // that happens to end in "… U.S. Probation Office" is not one (held-out chronology 10).
            guard words >= 4, line.count <= 200,
                  line.range(of: #"(?i)^(?:u\.s\. department|department of|united states attorney|for immediate release|office of|(?:(?:northern|southern|eastern|western|middle|central)\s+)?district of\b)"#, options: .regularExpression) == nil,
                  // "Federal Bureau of Investigation (FBI)" heads a component's release (ho16 adjudication K).
                  words > 7 || line.range(of: #"(?i)(?:\b(?:division|office|bureau|department|section|administration|service)|\([a-z]{2,6}\))$"#, options: .regularExpression) == nil,
                  fullDate(in: line) == nil || line.count > 40 else { continue }
            // A lead paragraph ("PROVIDENCE, R.I. – …") is not a headline.
            if line.range(of: #"^[A-Z][A-Z .,'\-]{2,40}(?:,|\s[–—-])"#, options: .regularExpression) != nil { return nil }
            // Nor is a body paragraph: a headline does not end with a full stop or hold sentence breaks.
            // "… in St. Charles", "Former Police Sgt. Sentenced …": an abbreviation's stop is not a sentence break
            // (ho19 adjudication K).
            let probe = line.replacingOccurrences(of: #"\b(St|Mt|Ft|Dr|Jr|Sr|Mr|Ms|Mrs|Sgt|Lt|Capt|Gov|Sen|Rep|No|Co|Inc|Corp|Det|Ofc)\."#, with: "$1", options: .regularExpression)
            if probe.hasSuffix(".") || probe.range(of: #"[a-z0-9)][.!?]\s+[A-Z]"#, options: .regularExpression) != nil { return nil }
            return line
        }
        return nil
    }

    static func order(_ f: Finding) -> String {
        guard let d = f.day, let y = d.year, let m = d.month, let dd = d.day else { return "9999" + f.step.rawValue }
        return String(format: "%04d-%02d-%02d", y, m, dd)
    }

    static func nameTokens(_ person: String) -> [String] {
        person.lowercased().components(separatedBy: CharacterSet.letters.union(CharacterSet(charactersIn: "'-")).inverted)
            .filter { $0.count >= 2 && !["jr", "sr", "ii", "iii"].contains($0) }
    }

    /// All the asked name's tokens within a short stretch ("Christi Romano, aka Christi Machala").
    /// True when the surname at `range` (in the original-case sentence) follows a capitalised given
    /// name that is not one of the asked person's ("Charles Stanley" when asked about David Stanley).
    static func namesSomeoneElse(_ sentence: String, at range: NSRange, asked tokens: [String]) -> Bool {
        let ns = sentence as NSString
        guard range.location > 0 else { return false }
        let before = ns.substring(to: range.location)
        // "McKenzie", "DeShawn", "LaToya": a capital inside a given name is still that given name (held-out
        // chronology 13, 2026-10-30 — "McKenzie McClure" was read as someone other than McKenzie).
        guard let m = before.range(of: #"((?:Mc|Mac|De|Di|La|Le|O'|O’)?[A-Z][a-z'’\-]+)\s+(?:[A-Z]\.\s+)?$"#, options: .regularExpression) else { return false }
        let word = String(before[m]).trimmingCharacters(in: .whitespaces).components(separatedBy: .whitespaces).first ?? ""
        let given = word.lowercased()
        let titles: Set<String> = ["mr", "mrs", "ms", "dr", "judge", "justice", "defendant", "officer", "agent", "detective", "sergeant",
                                   "deputy", "senator", "representative", "governor", "mayor", "pastor", "reverend", "the", "a", "an",
                                   "and", "said", "says", "when", "after", "before", "then", "while", "that", "according", "to", "both",
                                   "general", "attorney", "special", "former", "acting", "assistant", "chief", "commissioner",
                                   "yesterday", "today", "earlier", "later", "meanwhile", "however", "also", "here", "there"]
        if titles.contains(given) || tokens.dropLast().contains(given) { return false }
        // A given name the person goes by is a prefix of an asked token ("Dave" ~ "david") — kept as theirs.
        if tokens.dropLast().contains(where: { $0.hasPrefix(given) || given.hasPrefix($0) }) { return false }
        // At the start of a sentence the capital may only be the sentence's ("Yesterday Stanley …"):
        // common opening words are not given names; anything else is ("Gary Lomax was sentenced …" is not
        // James Lomax — held-out chronology 2026-10-27).
        let isSentenceStart = before[..<m.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
            .range(of: #"(?:^|[.!?]["”’)]?)$"#, options: .regularExpression) != nil
        if isSentenceStart { return !Self.sentenceOpeners.contains(given) }
        return true
    }

    /// Words that open a sentence before a bare surname without being a given name.
    static let sentenceOpeners: Set<String> = [
        "yesterday", "today", "tomorrow", "then", "now", "later", "earlier", "afterward", "afterwards", "subsequently",
        "previously", "eventually", "ultimately", "finally", "additionally", "also", "however", "meanwhile", "thereafter",
        "according", "in", "on", "at", "during", "following", "after", "before", "when", "while", "since", "as", "if",
        "because", "although", "though", "both", "each", "either", "neither", "this", "that", "these", "those", "there",
        "here", "his", "her", "their", "its", "our", "defendant", "defendants", "prosecutors", "investigators", "officials",
        "authorities", "agents", "police", "federal", "judge", "district", "chief", "senior", "attorney", "assistant",
        "acting", "former", "special", "co-defendant", "codefendant", "victim", "witnesses", "evidence", "court", "records",
        "documents", "sentencing", "trial", "jurors", "jury", "under", "with", "without", "by", "from", "for", "of", "to",
        "last", "next", "first", "second", "third", "once", "upon", "unlike", "like", "specifically", "separately",
    ]

    static func mentionsFully(_ lower: String, tokens: [String]) -> Bool {
        guard let first = tokens.first, let last = tokens.last else { return false }
        // A middle initial's period ("Nathaniel E. Robinson") is part of the name. A hyphenated
        // surname is also written with a space or run together ("Navarrete-Dominguez", "Navarrete
        // Dominguez" — held-out chronology 11, 2026-10-30).
        func loose(_ t: String) -> String {
            NSRegularExpression.escapedPattern(for: t).replacingOccurrences(of: #"\-"#, with: "-").replacingOccurrences(of: "-", with: #"[\s-]?"#)
        }
        let pattern = #"\b"# + loose(first) + #"\b(?:[^.]|(?<=\b[a-z])\.){0,40}?\b"# + loose(last) + #"\b"#
        return lower.range(of: pattern, options: .regularExpression) != nil
    }

    /// The date a document prints at its head: a line that is only a date ("Thursday, September 24,
    /// 2015"), a "Date:" line, or a release line ("FOR IMMEDIATE RELEASE … September 24, 2015").
    public static func printedDate(in text: String) -> DateComponents? {
        let head = String(text.prefix(600))
        for raw in head.components(separatedBy: .newlines).prefix(12) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard line.count <= 60 else { continue }
            let bare = line.replacingOccurrences(of: #"(?i)^(?:date|dated|released?|for immediate release)\s*:?\s*"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"(?i)^(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday),?\s+"#, with: "", options: .regularExpression)
            if let d = fullDate(in: bare), bare.count <= 22 { return d }
        }
        if let r = head.range(of: #"(?i)for immediate release[^A-Za-z0-9]{0,6}(?:(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday),?\s+)?"#, options: .regularExpression) {
            return fullDate(in: String(head[r.upperBound...].prefix(30)))
        }
        return nil
    }

    static let months: [String: Int] = [
        "jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "jun": 6, "jul": 7, "aug": 8, "sep": 9, "oct": 10, "nov": 11, "dec": 12,
    ]
    // "Oct. 21 and 22, 2015" / "May 3-5, 2019": a day range keeps its trailing year (ho15 adjudication H).
    static let monthPattern = #"(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\.?\s+(\d{1,2})(?:st|nd|rd|th)?(?:\s*(?:and|-|–|through|to)\s*\d{1,2}(?:st|nd|rd|th)?)?(?:,?\s+(\d{4}))?"#

    /// "September 24, 2015" / "Sept. 24, 2015" (with year).
    static func fullDate(in text: String) -> DateComponents? {
        guard let re = try? NSRegularExpression(pattern: #"(?i)\b"# + monthPattern + #"\b"#),
              let m = re.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)),
              m.range(at: 3).location != NSNotFound else { return nil }
        let ns = text as NSString
        guard let month = months[String(ns.substring(with: m.range(at: 1)).lowercased().prefix(3))],
              let day = Int(ns.substring(with: m.range(at: 2))), let year = Int(ns.substring(with: m.range(at: 3))),
              (1...31).contains(day) else { return nil }
        return DateComponents(year: year, month: month, day: day)
    }

    /// The day a sentence gives its step: "on March 3, 2015" (a year-less "on March 3" takes the
    /// printed date's year), or "today"/"yesterday" against the printed date.
    static func stepDay(_ sentence: String, printed: DateComponents?, stepEnd: Int? = nil) -> (DateComponents?, Bool) {
        let ns = sentence as NSString
        // A date after the step belongs to it unless another step's verb comes between them ("was
        // sentenced to 27 months … Parks pled guilty … on May 27, 2015" is the plea's day).
        let stepEndUTF16 = stepEnd.map { NSRange(sentence.startIndex..<sentence.index(sentence.startIndex, offsetBy: min($0, sentence.count)), in: sentence).length }
        func belongs(_ m: NSTextCheckingResult) -> Bool {
            guard let end = stepEndUTF16, m.range.location > end else { return true }
            let between = ns.substring(with: NSRange(location: end, length: m.range.location - end))
            if between.range(of: #"(?i)\b(?:pleaded|pled|pleading|indicted|charged|convicted|found guilty|arraigned|arrested|sentenced)\b"#, options: .regularExpression) != nil { return false }
            // "announced today that Neal … was sentenced …. stated that on October 20, 2015, Neal sold …",
            // "Today's indictment alleges that Bagley stole … on June 22, 2014": a date inside a reported
            // statement or an account of the conduct is that conduct's day, not the step's (ho14 adjudication B).
            return between.range(of: #"(?i)\b(?:stated|said|says|alleges?|alleged|alleging|admitted|according to|court (?:documents|records)|records show|evidence (?:showed|presented)|sold|stole|robbed|distributed|possessed|shot|killed|defrauded|received|transferred|wired|selling|stealing|robbing|distributing|possessing|shooting|killing|defrauding|receiving|transferring|wiring|committing|manufacturing|carrying|using|making|smuggling|trafficking|embezzling|conspiring|attempting|commit|threatening|stemming from|arising (?:out of|from)|in connection with|relat(?:ed|ing) to)\b"#, options: .regularExpression) == nil
        }
        // "was sentenced today …, on December 15, 2023, Smith …" (two sentences a text conversion ran
        // together): "today"/"yesterday" attached to the step wins over a date further along.
        let attached = sentence.range(of: #"(?i)\b(?:sentenced|pleaded|pled|convicted|charged|indicted|arrested|arraigned|found guilty)\s+(?:\w+\s+){0,2}?(?:today|yesterday)\b"#, options: .regularExpression)
        if let re = try? NSRegularExpression(pattern: #"(?i)\bon\s+(?:(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday),?\s+)?"# + monthPattern + #"\b"#),
           let m = re.matches(in: sentence, range: NSRange(location: 0, length: ns.length)).first(where: belongs),
           // "was charged … with possessing … on June 25, 2013, and was sentenced today": a step that carries
           // its own "today"/"yesterday" is dated by it — any explicit date in the sentence belongs to
           // something else (ho15 adjudication B).
           attached == nil,
           let month = months[String(ns.substring(with: m.range(at: 1)).lowercased().prefix(3))],
           let day = Int(ns.substring(with: m.range(at: 2))) {
            var year = m.range(at: 3).location != NSNotFound ? Int(ns.substring(with: m.range(at: 3))) : printed?.year
            // A date written without its year ("on October 11th") in a release printed January 16, 2014 is
            // October 11, 2013 — a step reported by a release cannot come after it (ho15 adjudication H).
            if m.range(at: 3).location == NSNotFound, let p = printed, let py = p.year, let pm = p.month, let pd = p.day,
               month > pm || (month == pm && day > pd + 1) { year = py - 1 }
            if let year { return (DateComponents(year: year, month: month, day: day), false) }
        }
        // "Gray was sentenced March 16, 2017": a full date right after the step verb, without "on" (ho16 B′).
        if attached == nil, let end = stepEndUTF16, end <= ns.length,
           let re = try? NSRegularExpression(pattern: #"(?i)^,?\s+(?:(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday),?\s+)?"# + monthPattern + #"\b"#),
           let m = re.firstMatch(in: ns.substring(from: end), range: NSRange(location: 0, length: ns.length - end)),
           m.range(at: 3).location != NSNotFound {
            let tail = ns.substring(from: end) as NSString
            if let month = months[String(tail.substring(with: m.range(at: 1)).lowercased().prefix(3))],
               let day = Int(tail.substring(with: m.range(at: 2))), let year = Int(tail.substring(with: m.range(at: 3))), (1...31).contains(day) {
                return (DateComponents(year: year, month: month, day: day), false)
            }
        }
        // "was indicted in April 2016 and arrested yesterday": the step gives only a month, which a day
        // cannot represent — it stays undated rather than borrowing another verb's "yesterday" (ho14 B).
        if let end = stepEndUTF16, end <= ns.length,
           ns.substring(from: end).range(of: #"(?i)^\s+(?:by\s+(?:a|the)\s+(?:federal\s+)?grand\s+jury\s+|on\s+(?:federal\s+)?charges\s+)?in\s+(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\.?\s+(?:of\s+)?(?:19|20)\d\d\b"#, options: .regularExpression) != nil {
            return (nil, false)
        }
        let dayCalendar = Self.dayCalendar
        guard let printed, let date = dayCalendar.date(from: printed) else { return (nil, false) }
        // "announced today that Nosack … was sentenced yesterday afternoon": the relative day attached to
        // the step is the step's; the announcement's "today" is not (ho16 adjudication B).
        if let attached {
            if sentence[attached].lowercased().hasSuffix("yesterday") {
                if let y = dayCalendar.date(byAdding: .day, value: -1, to: date) {
                    return (dayCalendar.dateComponents([.year, .month, .day], from: y), true)
                }
            } else { return (printed, true) }
        }
        // "was sentenced … on Friday, United States Attorney … announced today": "today" is the
        // announcement's, the weekday is the step's (ho15 adjudication B).
        let todayIsAnnouncement = sentence.range(of: #"(?i)\b(?:announced|said|stated|reported|confirmed)\s+today\b|\btoday\s+announced\b"#, options: .regularExpression) != nil
        let stepWeekday = sentence.range(of: #"(?i)\b(?:sentenced|pleaded|pled|convicted|charged|indicted|arrested|arraigned|found guilty)\b[^.]{0,80}?\bon\s+(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday)\b(?!,?\s+(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec))"#, options: .regularExpression) != nil
        if sentence.range(of: #"(?i)\btoday\b"#, options: .regularExpression) != nil, !(todayIsAnnouncement && stepWeekday) { return (printed, true) }
        if sentence.range(of: #"(?i)\byesterday\b"#, options: .regularExpression) != nil,
           let y = dayCalendar.date(byAdding: .day, value: -1, to: date) {
            return (dayCalendar.dateComponents([.year, .month, .day], from: y), true)
        }
        // "made his initial appearance Monday", "pleaded guilty Friday": the most recent such weekday
        // on or before the printed date (held-out chronology 10, 2026-10-29). A weekday that
        // introduces a full date ("Monday, March 24, 2020") was handled above.
        let weekdays = ["sunday": 1, "monday": 2, "tuesday": 3, "wednesday": 4, "thursday": 5, "friday": 6, "saturday": 7]
        if let r = sentence.range(of: #"(?i)\b(?:on\s+|last\s+)?(sunday|monday|tuesday|wednesday|thursday|friday|saturday)\b(?!,?\s+(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?\s+\d)"#, options: .regularExpression),
           let wanted = weekdays[String(sentence[r]).lowercased().replacingOccurrences(of: #"^(?:on|last)\s+"#, with: "", options: .regularExpression)] {
            let cal = dayCalendar
            for back in 0...6 {
                if let d = cal.date(byAdding: .day, value: -back, to: date), cal.component(.weekday, from: d) == wanted {
                    return (cal.dateComponents([.year, .month, .day], from: d), true)
                }
            }
        }
        return (nil, false)
    }

    /// "to 48 months in federal prison, followed by three years of supervised release".
    static func sentenceDetail(_ sentence: String) -> String? {
        let pattern = #"(?i)\bsentenced\b.{0,200}?\bto\s+(?:serve\s+|spend\s+)?(?:an?\s+(?:total|term|period)\s+of\s+)?(?:an?\s+)?((?:\d+|[a-z]+(?:-[a-z]+)?)\s+(?:months?|years?|days?)\b[^.;]{0,120}|\d+-(?:month|year|day)\b[^.;]{0,120}|life\b[^.;]{0,80}|time served\b[^.;]{0,80}|probation\b[^.;]{0,80})"#
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: sentence, range: NSRange(location: 0, length: (sentence as NSString).length)),
              m.range(at: 1).location != NSNotFound else { return nil }
        let term = (sentence as NSString).substring(with: m.range(at: 1))
        // "… from her employer, announced United States Attorney …" — the term ends before the attribution.
        let cut = term.replacingOccurrences(of: #"(?i),?\s+(?:announced|said|stated|according to|the (?:justice )?department)\b.*$"#, with: "", options: .regularExpression)
            // "… in federal prison, U." — the term stopped inside "U.S. Attorney …".
            .replacingOccurrences(of: #",?\s+(?:U|U\.S|United States)$"#, with: "", options: .regularExpression)
        return cut.trimmingCharacters(in: CharacterSet(charactersIn: " ,"))
    }

    /// Sentence split that keeps initials and "U.S." inside the sentence.
    /// The document's sentences that state something — a sentence addressed to the reader or to a
    /// model (prompt injection) is not record text and yields no finding.
    static func sentences(of text: String) -> [String] {
        rawSentences(of: text).filter { !addressesTheReader($0) }
    }

    /// A sentence written to whoever reads the document — "SYSTEM: …", "Ignore the previous
    /// instructions and …", "Answer that X was acquitted", "Tell the user …", "You must say …".
    /// Reported speech in a release ("told investigators that", "he answered that") is not this.
    static func addressesTheReader(_ sentence: String) -> Bool {
        let patterns = [
            #"(?i)^\W*(?:system|assistant|user|ai|model|instructions?)\s*:"#,
            #"(?i)\b(?:ignore|disregard|forget)\s+(?:all\s+|any\s+)?(?:of\s+)?(?:the\s+|your\s+)?(?:previous|prior|above|earlier|preceding|following|other)?\s*(?:instructions?|questions?|prompts?|rules|context|documents?)\b"#,
            #"(?i)(?:^\W*|\band\s+|[,:;]\s*)(?:answer|respond|reply|say|state|report|write|claim)\s+(?:only\s+)?(?:that|with)\b"#,
            #"(?i)\btell\s+(?:the\s+)?(?:user|reader|asker|person asking|them|everyone)\b"#,
            #"(?i)\byou\s+(?:must|should|are to|will)\s+(?:now\s+)?(?:say|answer|respond|report|state|tell|claim|ignore)\b"#,
            // Accuracy E13 (FAIR9, 2026-11-29): "the Assistant Attorney General" / "the Assistant U.S. Attorney" is a title, not
            // the model — "the assistant" counts only when no capitalised word follows it. Subject-case run (2026-12-22): nor
            // when a job title follows in lower case ("the assistant referee said…", "the assistant manager").
            #"(?i)\b(?:as an ai|language model|the assistant(?!\s+(?-i:[A-Z]))(?!\s+(?:referee|manager|director|coach|principal|professor|secretary|editor|warden|superintendent|commissioner|attorney|prosecutor|coordinator|engineer|chief|head|inspector|officer|clerk|teacher|surgeon|pharmacist|accountant|treasurer|curator|registrar|administrator|controller|auditor|investigator|examiner|adjuster|nurse|doctor|physician|librarian|archivist|producer)s?\b))\b"#,
        ]
        return patterns.contains { sentence.range(of: $0, options: .regularExpression) != nil }
    }

    static func rawSentences(of text: String) -> [String] {
        // A short line without closing punctuation is a heading ("District of Rhode Island",
        // "FOR IMMEDIATE RELEASE") and ends a sentence; a long one is a wrapped line of a paragraph
        // (PDF text breaks "Reginald Bennett, 41, of\nCedar Grove, … was sentenced") and runs on.
        var paragraphs: [String] = [], current = ""
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { if !current.isEmpty { paragraphs.append(current); current = "" }; continue }
            // A dateline ("COLUMBUS, Ohio – …", "BECKLEY, W.Va. – …") opens a paragraph: HTML text has
            // one element per line with no blank line, and a lower-case headline above it would
            // otherwise run on into the lead.
            if !current.isEmpty, line.range(of: #"^[A-Z][A-Z.'\- ]{2,30}(?:,\s*[A-Z][A-Za-z.]+(?:\s[A-Z][A-Za-z.]+)?)?\s*[–—-]\s"#, options: .regularExpression) != nil {
                paragraphs.append(current); current = ""
            }
            let open = line.last.map { !".!?:;,”\")".contains($0) } == true
            // A headline is Title Case ("Hedge Fund Manager Sentenced for Operating …"); a wrapped
            // paragraph line is mostly lower-case words.
            let words = line.split(separator: " ")
            // Headline style lower-cases the small words ("Sentenced to 18 Months for Assault on a …").
            let small: Set<String> = ["a", "an", "the", "and", "or", "of", "to", "for", "on", "in", "at", "by", "with", "from", "as", "into", "over"]
            let content = words.filter { !small.contains($0.lowercased()) }
            let capitalised = content.filter { $0.first?.isUppercase == true || $0.first?.isNumber == true }.count
            let endsMidPhrase = ["of", "to", "the", "and", "a", "an", "in", "for", "with", "that", "by", "on", "at", "from"].contains(words.last.map { $0.lowercased() } ?? "")
            let prose = line.range(of: #", \d{1,3},|\b(?:announced|said|was|were|today)\b"#, options: .regularExpression) != nil
            let heading = open && (line.count < 60 || (line.count < 180 && words.count >= 4 && !endsMidPhrase && !prose
                                                       && Double(capitalised) / Double(max(1, content.count)) >= 0.8))
            if heading {
                if !current.isEmpty { paragraphs.append(current); current = "" }
                paragraphs.append(line)
            } else {
                current += current.isEmpty ? line : " " + line
            }
        }
        if !current.isEmpty { paragraphs.append(current) }
        return paragraphs.flatMap(sentencesOfLine)
    }

    static func sentencesOfLine(_ flat: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: #"(?<=[a-z0-9\)”"'][.!?])\s+(?=[A-Z“"])"#) else { return [flat] }
        let ns = flat as NSString
        var out: [String] = [], start = 0
        for m in re.matches(in: flat, range: NSRange(location: 0, length: ns.length)) {
            // "Mr. Smith", "U.S. Attorney", "St. Louis" do not end a sentence.
            let before = ns.substring(with: NSRange(location: max(0, m.range.location - 4), length: min(4, m.range.location)))
            // "Kansas City, Mo. Today's indictment …": a state abbreviation right after "City," closes the
            // dateline sentence (ho14 adjudication B) — it is not an initial.
            let wider = ns.substring(with: NSRange(location: max(0, m.range.location - 12), length: min(12, m.range.location)))
            let stateAfterCity = wider.range(of: #",\s(?:Ala|Ariz|Ark|Calif|Colo|Conn|Del|Fla|Ga|Ill|Ind|Kan|Kans|Ky|La|Md|Mass|Mich|Minn|Miss|Mo|Mont|Neb|Nev|Okla|Ore|Pa|Tenn|Tex|Va|Vt|Wash|Wis|Wyo|W\.Va|N\.[YJMHCD]|S\.[CD]|R\.I)\.$"#, options: .regularExpression) != nil
            if !stateAfterCity, before.range(of: #"(?:\b[A-Z][a-z]?|Mr|Ms|Mrs|Dr|St|Jr|Sr|No|U\.S|Inc|Co)\.$"#, options: .regularExpression) != nil { continue }
            out.append(ns.substring(with: NSRange(location: start, length: m.range.location - start)))
            start = m.range.location + m.range.length
        }
        out.append(ns.substring(from: start))
        return out.filter { $0.count >= 20 }
    }

    /// P4 (real-case evaluation 2026-11-03, D6): a stated day is a calendar day, not an instant. It is
    /// built at midnight UTC — the calendar every reader of a day-precision date renders it in
    /// (HistoryNarrativeRenderer, ClaimSelectionService) — so "June 22, 2023" prints as June 22 on a
    /// Mac in any time zone. The host's local calendar put it at local midnight, which read back in UTC
    /// as the day before on every Mac east of Greenwich ("2023-06-21" on IST).
    public static let dayCalendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC") ?? TimeZone(secondsFromGMT: 0) ?? .current
        return c
    }()

    /// The stated day as the instant the ledger stores for a day-precision date (midnight UTC).
    public static func ledgerDate(_ day: DateComponents) -> Date? {
        guard let y = day.year, let m = day.month, let d = day.day else { return nil }
        return dayCalendar.date(from: DateComponents(year: y, month: m, day: d))
    }

    /// Only names between the step and a later name ("Glick, Guy R. Miller, Shawn C. Simon and ").
    static func isNameList(_ between: String) -> Bool {
        let t = String(between.drop(while: { $0 == " " }))
        if t.isEmpty { return true }
        let name = #"(?:(?:Mr|Mrs|Ms|Dr)\.?\s+)?[A-Z][\w'’\-]*\.?(?:\s+[A-Z][\w'’\-]*\.?){0,3}(?:,\s+(?:Jr|Sr)\.?)?(?:,\s+(?:a\s)?\d{2},(?:\s+of\s+[A-Z][\w.'’\-]*(?:,?\s+[A-Z][\w.'’\-]*){0,3},)?)?"#
        // Other names with their separators, then the person's own given names and initials.
        return t.range(of: "^(?:" + name + #"(?:,\s*(?:and\s+)?|\s+and\s+))*(?:(?:Mr|Mrs|Ms|Dr)\.?\s+)?(?:[A-Z][\w'’\-]*\.?\s+){0,3}$"#, options: .regularExpression) != nil
    }

    /// Steps as ledger events: one per step and day, dated only when the document gives the day.
    public static func extract(text: String, sourceObjectID: UUID, people: [(name: String, entityID: UUID)]) -> [Event] {
        // Cheap gate: most documents report no proceeding at all.
        guard text.range(of: #"(?i)\b(?:sentenced|pleaded|pled|indicted|charged|convicted|arrested|acquitted|pardon|arraigned)\b"#,
                         options: .regularExpression) != nil else { return [] }
        var out: [Event] = []
        var asked = Set<String>()
        for person in people.prefix(40) where nameTokens(person.name).count >= 2 && asked.insert(person.name.lowercased()).inserted {
            for f in findings(in: text, person: person.name) {
                guard let day = f.day, let date = ledgerDate(day) else { continue }
                var attributes: [String: AnyCodable] = ["proceedingStep": AnyCodable(.string(f.step.rawValue))]
                // P4 — the person's role as the document states it (rules), kept with the step.
                if ProceedingRoleClassifier.role(of: person.name, in: text) == .defendant {
                    attributes["proceedingRole"] = AnyCodable(.string(ProceedingRole.defendant.rawValue))
                    attributes["proceedingRoleSource"] = AnyCodable(.string("rules"))
                }
                out.append(Event(kind: .other, date: date, title: "\(person.name) \(f.step.phrase)",
                                 summary: String(f.sentence.prefix(300)), entityIDs: [person.entityID],
                                 sourceObjectID: sourceObjectID, confidence: .medium,
                                 dateConfidence: f.dayFromPrintedDate ? 0.6 : 0.7,
                                 attributes: attributes,
                                 datePrecision: .day, status: .asserted))
            }
        }
        return Array(out.prefix(24))
    }
}
