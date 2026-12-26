//
//  NameParts.swift
//  Kalsmritikosh
//
//  Names with particles, honorifics and company suffixes (FAIR6 §9, midway q2, owner 2026-11-26: "it should work for ANY
//  case"). One reader of the parts of a person's or a company's name, used wherever the app recognises or compares names
//  mechanically — the difference classifier's sets of names, the `about` match of VerifiedAnswerComposer, the party
//  matching of the money work (CaseAIUnderstanding.partyFlows, CaseMoneyLedger), the second look's checklist and the
//  briefing's name words.
//    • Lower-case particles are part of the name: "del Cueto", "de la Cruz", "van der Berg", "bin Rashid", "al-Rashid".
//    • Joined and split writings of one surname are one: "McDonald" = "Mc Donald", "O'Brien" = "OBrien", "al-Rashid" =
//      "Al Rashid" = "AlRashid", "Smith-Jones" = "Smith Jones" (compared with the spaces, hyphens and apostrophes removed).
//    • Honorifics (Mr, Mrs, Ms, Dr, Sir, Dame, Shri, Smt, Sri, …), generational suffixes (Jr, Sr, III) and company legal forms
//      (Ltd, Limited, LLC, Inc, Corp, plc, Pty Ltd, GmbH, AG, SA, NV, BV, Pvt Ltd, LLP, …) are not part of the name key.
//    • Initials with or without dots ("J. Kerr", "J Kerr") match their given name's first letter, nothing else.
//  Never merged: a different surname, a different given name with the same surname, a particle that differs ("al" vs "el"),
//  or a transliteration variant ("Iyer" / "Ayyar") — those stay different here (at most "may be the same" elsewhere).
//

import Foundation

public nonisolated enum NameParts {
    // MARK: - Word lists

    /// Name particles of many naming traditions (lower-cased). Part of a surname, never a name on their own.
    public static let particles: Set<String> = ["de", "del", "della", "delle", "dei", "degli", "di", "da", "dal", "dalla", "dos", "das", "do",
                                                "du", "des", "van", "von", "der", "den", "ter", "ten", "te", "le", "la", "lo", "los", "las",
                                                "bin", "binti", "binte", "ibn", "bint", "al", "el", "abu", "ben", "bar", "mc", "mac", "st", "y", "zu", "af", "av",
                                                "ni", "nic", "ui"]
    /// Particles written lower-case BEFORE a capitalised name word that start a name ("del Cueto", "van der Berg", "al-Rashid").
    /// Narrower than `particles`: English words that read as particles ("do", "y", "st", "bar", "mac") never start a name.
    static let leadingParticles: [String] = ["della", "delle", "degli", "dalla", "binti", "binte", "bint", "del", "dei", "dal", "dos", "das",
                                             "des", "van", "von", "der", "den", "ter", "ten", "bin", "ibn", "abu", "ben", "de", "di", "da",
                                             "du", "le", "la", "al", "el", "zu"]
    /// Particles that are also given names ("Ben", "Abu", "Mac"): written capitalised first, they are the given name.
    static let givenLikeParticles: Set<String> = ["ben", "abu", "bar", "mac", "st", "y", "do", "te", "lo"]
    /// Titles and honorifics, in any of the case's conventions (dots dropped).
    public static let honorifics: Set<String> = ["mr", "mrs", "ms", "miss", "mx", "dr", "prof", "professor", "sir", "dame", "lord", "lady",
                                                 "shri", "sri", "smt", "shrimati", "kumari", "km", "hon", "rev", "fr", "sheikh", "mme",
                                                 "mlle", "herr", "frau", "messrs", "doctor", "doctors", "drs"]
    /// Generational suffixes.
    public static let generational: Set<String> = ["jr", "sr", "ii", "iii", "iv", "junior", "senior"]
    /// Company legal forms of any jurisdiction (dots dropped: "S.A." → "sa", "B.V." → "bv").
    public static let legalForms: Set<String> = ["ltd", "limited", "pvt", "private", "llc", "llp", "lp", "inc", "incorporated", "corp",
                                                 "corporation", "co", "company", "plc", "gmbh", "ag", "kg", "sa", "sas", "sarl", "srl", "spa",
                                                 "bv", "nv", "pty", "pte", "kk", "oy", "oyj", "ab", "as", "asa", "aps", "bhd", "sdn", "pjsc", "ojsc",
                                                 "jsc", "ooo", "lda", "ltda", "cv", "se"]

    // MARK: - Tokens

    /// The name's words, diacritics and width folded, lower-cased, with joined forms made one word: an apostrophe after an
    /// O/D/L prefix ("O'Brien" → "obrien", "D'Souza" → "dsouza") and a hyphen inside a name ("Smith-Jones" → "smithjones",
    /// "al-Rashid" → "alrashid") join; dotted initials join ("S.A." → "sa"); a possessive "'s" is dropped; "M/s" is dropped.
    /// `lower[i]` says whether the word was written starting lower-case ("del").
    public static func words(_ s: String) -> (tokens: [String], lower: [Bool]) {
        var t = s.replacingOccurrences(of: #"['’]s(?![\p{L}])"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)(?<![\p{L}])m/s\.?(?![\p{L}])"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"(?<![\p{L}])([OoDdLl])['’]\s?(?=\p{L})"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"(?<=\p{L})[-‐‑](?=\p{L})"#, with: "", options: .regularExpression)
        // Dotted initials of a legal form or an abbreviation: "S.A." → "SA", "B.V." → "BV", "P.L.C." → "PLC".
        t = t.replacingOccurrences(of: #"(?<![\p{L}])(\p{L})\.(?=\p{L}\.)"#, with: "$1", options: .regularExpression)
        var tokens: [String] = [], lower: [Bool] = []
        for w in t.split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
            tokens.append(String(w).folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil))
            lower.append(w.first?.isLowercase ?? false)
        }
        return (tokens, lower)
    }

    /// One name, read into its parts.
    public struct Parsed: Sendable, Equatable {
        /// Given names and initials, in order ("bradley", "j").
        public let given: [String]
        /// The surname with its particles, in order ("del", "cueto").
        public let surname: [String]
        /// A legal form was written (the name is a company's).
        public let isCompany: Bool
        /// Every name word, honorifics, generational suffixes and legal forms aside.
        public let core: [String]
        /// The surname compared: particles and surname joined ("delcueto", "mcdonald", "alrashid").
        public var surnameKey: String { surname.joined() }
        /// The whole name compared: every core word joined.
        public var compact: String { core.joined() }
    }

    /// The parts of one written name. "Kerr, Bradley J." (surname first, a comma) reads as "Bradley J. Kerr". A word written
    /// lower-case that is a particle, or a particle right before the last word, belongs to the surname ("Juan del Cueto",
    /// "Dick Van Dyke"); the FIRST word is a given name unless it was written lower-case ("Ben Smith", but "del Cueto").
    public static func parse(_ name: String) -> Parsed {
        var text = name
        let commaParts = name.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if commaParts.count == 2 {
            let after = words(commaParts[1]).tokens
            let tail = after.filter { !legalForms.contains($0) && !generational.contains($0) && !honorifics.contains($0) }
            // "Kerr, Bradley" — not "Acme, Inc" and not "Smith, Jr".
            if !tail.isEmpty { text = commaParts[1] + " " + commaParts[0] }
        }
        let w = words(text)
        var tokens = w.tokens, lower = w.lower
        var isCompany = false
        var titled = false
        while let f = tokens.first, honorifics.contains(f), tokens.count > 1 { tokens.removeFirst(); lower.removeFirst(); titled = true }
        while let l = tokens.last, tokens.count > 1, legalForms.contains(l) || generational.contains(l) {
            if legalForms.contains(l) { isCompany = true }
            tokens.removeLast(); lower.removeLast()
        }
        if tokens.contains(where: { legalForms.contains($0) && !["co", "as", "se", "sa", "cv", "ab"].contains($0) }) { isCompany = true }
        guard let last = tokens.indices.last else { return Parsed(given: [], surname: [], isCompany: isCompany, core: []) }
        var start = last
        while start > 0 {
            let p = start - 1
            // A single letter is an initial, never a particle ("Y. abu Bakr").
            guard particles.contains(tokens[p]), tokens[p].count > 1 || lower[p] else { break }
            // The first word is a given name unless written lower-case ("Ben Smith", "Al Gore" vs "del Cueto"), or a particle
            // before another particle ("De la Cruz", "Van der Berg").
            // After a title, a particle is the surname's ("Mr Van Dyke", "Dr. Ní Bhriain") unless it is also a given name.
            if p == 0 && !lower[p] && !(start < last && particles.contains(tokens[start])) && !(titled && !givenLikeParticles.contains(tokens[p])) { break }
            start = p
        }
        return Parsed(given: Array(tokens[..<start]), surname: Array(tokens[start...]), isCompany: isCompany, core: tokens)
    }

    /// The key a set of names is compared by: a company's whole name, a person's surname with its particles.
    public static func key(_ name: String) -> String {
        let p = parse(name)
        return p.isCompany ? "c:" + p.compact : "p:" + p.surnameKey
    }

    /// The same person or company, written two ways. A company (a legal form on either side): the same name words, legal
    /// forms aside ("Acme Holdings" = "ACME HOLDINGS LTD"). A person: the same surname with the same particles (joined and
    /// split writings alike), and given names that agree — either side has none ("Mr del Cueto"), the same first given name,
    /// an initial of it ("J. Kerr" = "John Kerr"), or the same given names joined ("Jean-Pierre" = "Jean Pierre"). A different
    /// surname, a different particle, or a different given name with the same surname is never the same.
    public static func same(_ a: String, _ b: String) -> Bool {
        let x = parse(a), y = parse(b)
        guard !x.core.isEmpty, !y.core.isEmpty else { return false }
        // One name written joined and split ("Al-Rashid" / "Al Rashid", "Mc Donald" / "McDonald").
        if x.compact == y.compact { return true }
        if x.isCompany || y.isCompany { return x.compact == y.compact }
        guard x.surnameKey == y.surnameKey else { return false }
        return givenAgree(x.given, y.given)
    }

    /// Given names that agree (see `same`).
    static func givenAgree(_ a: [String], _ b: [String]) -> Bool {
        guard let f = a.first, let g = b.first else { return true }
        if f == g || a.joined() == b.joined() { return true }
        if f.count == 1, g.hasPrefix(f) { return true }
        if g.count == 1, f.hasPrefix(g) { return true }
        return false
    }

    /// Two written names that are one name with the spaces, hyphens and apostrophes removed ("McDonald" / "Mc Donald").
    public static func compactEqual(_ a: [String], _ b: [String]) -> Bool { !a.isEmpty && a.joined() == b.joined() }

    // MARK: - Finding names in text

    /// One capitalised name word: an optional "al-"/"el-" or d'/l' prefix, Mc/Mac/O'/D'/De/Di/La/Le/Van prefixes inside the
    /// word, hyphenated parts ("Smith-Jones"), any script's capitals ("Émile", "Øyvind"); or an initial, with or without a dot.
    static let wordPattern = #"(?:(?:(?:[Aa]l|[Ee]l)[-‐‑]|[dl]['’])?(?:Mc|Mac|O['’]|D['’]|L['’]|De|Di|Da|Du|La|Le|Van|Von)?\p{Lu}[\p{Ll}'’]+(?:[-‐‑]\p{Lu}[\p{Ll}'’]+)*(?![\p{L}])|\p{Lu}\.(?!\p{L})|\p{Lu}(?=\s+\p{Lu}))"#
    /// Particles between or before name words ("de la", "van der", "bin", "y").
    static var particleAlternation: String { (leadingParticles + ["do", "y"]).sorted { $0.count > $1.count }.joined(separator: "|") }

    /// The name pattern: optional lower-case leading particles, a name word, then up to five more words each optionally
    /// preceded by up to three particles ("Carmen Lourdes del Cueto", "Maria de la Cruz", "Ludwig van der Rohe").
    static let namePattern: NSRegularExpression? = {
        let lead = leadingParticles.sorted { $0.count > $1.count }.joined(separator: "|")
        let p = "(?:" + particleAlternation + ")"
        let pattern = #"(?:(?<![\p{L}'’\-])(?:(?:"# + lead + #")\s+){1,3}(?=\p{Lu}))?"# + wordPattern
            + #"(?:\s+(?:"# + p + #"\s+){0,3}"# + wordPattern + #"){0,5}"#
        return try? NSRegularExpression(pattern: pattern)
    }()

    /// The raw capitalised name runs of a text (titles and initials NOT yet removed), with their ranges.
    static func nameRuns(in text: String) -> [String] {
        guard let re = namePattern else { return [] }
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) }
    }

    /// The surname of a name as written in text, particles included ("Carmen Lourdes del Cueto" → "del Cueto"), lower-cased
    /// and folded. For keys that compare surnames only.
    public static func surname(_ name: String) -> String { parse(name).surname.joined(separator: " ") }
}
