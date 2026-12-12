//
//  AccuracyNamePartsTests.swift
//  KalsmritikoshTests
//
//  Names with particles, honorifics and company suffixes (FAIR6 §9, midway q2, 2026-11-26): "del Cueto" was not read as a
//  name, so the difference classifier called a plea-list difference "genuine". Fixed universally in `NameParts`, used by the
//  difference classifier, the `about` match (VerifiedAnswerComposer.namesInPassage), names(in:), the money party matching
//  (CaseAIUnderstanding.partyKey / nameContained / partyFlows, CaseMoneyLedger.nameKey), the second look's checklist and the
//  briefing's name words. Property-style over generated variants (names of many cultures × particles × orders × honorifics
//  × initials × company suffixes) plus negatives: a different surname, a different particle, a different given name with the
//  same surname and a transliteration variant are never matched.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Accuracy — names with particles, honorifics and company suffixes")
struct AccuracyNamePartsTests {
    /// (given, particle(s), surname) across naming traditions.
    static let people: [(String, String, String)] = [
        ("Carmen", "del", "Cueto"), ("Maria", "de la", "Cruz"), ("Ana", "de", "Souza"), ("Lucia", "della", "Robbia"),
        ("Marco", "di", "Stefano"), ("Paulo", "da", "Silva"), ("Joao", "dos", "Santos"), ("Rita", "das", "Neves"),
        ("Pierre", "du", "Pont"), ("Jan", "van", "Dijk"), ("Pieter", "van der", "Berg"), ("Ursula", "von", "Trapp"),
        ("Gerrit", "ter", "Horst"), ("Jean", "le", "Carre"), ("Sofia", "la", "Torre"), ("Ahmed", "bin", "Rashid"),
        ("Nur", "binti", "Hassan"), ("Ali", "ibn", "Sina"), ("Fatima", "bint", "Khalid"), ("Omar", "al", "Farouq"),
        ("Hosni", "el", "Sayed"), ("Yusuf", "abu", "Bakr"), ("David", "ben", "Ami"), ("Grietje", "den", "Uyl"),
        ("Hans", "der", "Kleine"), ("Émile", "de", "Lévy"),
    ]
    /// Plain names (no particle) of many cultures, for honorific / initial / order variants and negatives.
    static let plain: [(String, String)] = [
        ("Bradley", "Kerr"), ("Priya", "Iyer"), ("Wei", "Zhang"), ("Kwame", "Mensah"), ("Olga", "Ivanova"), ("Sean", "O'Brien"),
        ("Ronald", "McDonald"), ("Fiona", "MacLeod"), ("Anne", "Smith-Jones"), ("Søren", "Kierkegaard"), ("Chidi", "Okafor"),
        ("Hiroshi", "Tanaka"), ("Rajesh", "Kumar"), ("José", "Núñez"), ("Aoife", "Ní Bhriain"),
    ]
    static let honorifics = ["Mr", "Mr.", "Mrs", "Ms.", "Dr", "Dr.", "Sir", "Dame", "Shri", "Smt", "Sri", "Prof."]
    static let suffixes = ["Ltd", "Limited", "LLC", "Inc", "Inc.", "Corp", "plc", "Pty Ltd", "GmbH", "AG", "S.A.", "SA", "N.V.", "BV",
                           "Pvt Ltd", "Pvt. Ltd.", "LLP"]

    static func variants(_ g: String, _ p: String, _ s: String) -> [String] {
        let full = "\(g) \(p) \(s)", initial = String(g.prefix(1))
        return [full, "\(initial). \(p) \(s)", "\(initial) \(p) \(s)", "\(p) \(s), \(g)", "\(g.uppercased()) \(p.uppercased()) \(s.uppercased())"]
            + honorifics.map { "\($0) \(full)" } + honorifics.prefix(4).map { "\($0) \(p) \(s)" }
    }

    @Test("Particles are part of a person's name: every variant is the same person; another surname, particle or given name never is")
    func particleVariants() {
        for (i, (g, p, s)) in Self.people.enumerated() {
            let all = Self.variants(g, p, s)
            for a in all { for b in all { #expect(NameParts.same(a, b), "\(a) ≈ \(b)") } }
            // The surname carries its particles.
            #expect(NameParts.parse("\(g) \(p) \(s)").surname == NameParts.words("\(p) \(s)").tokens, "\(g) \(p) \(s)")
            // Negatives: a different surname, a different given name with the same surname, the surname without its particle.
            let (og, op, os) = Self.people[(i + 1) % Self.people.count]
            #expect(!NameParts.same("\(g) \(p) \(s)", "\(g) \(op) \(os)") || (op == p && os == s), "surname \(s) vs \(os)")
            #expect(!NameParts.same("\(g) \(p) \(s)", "\(og) \(p) \(s)") || og == g, "given \(g) vs \(og)")
            #expect(!NameParts.same("\(g) \(p) \(s)", "\(g) \(s)"), "\(p) \(s) vs \(s)")
        }
        // A different particle is a different name; transliteration variants are never merged.
        #expect(!NameParts.same("Omar al Farouq", "Omar el Farouq"))
        #expect(!NameParts.same("Ana de Souza", "Ana da Souza"))
        #expect(!NameParts.same("Priya Iyer", "Priya Ayyar"))
        #expect(!NameParts.same("Brock Taylor", "Jonathan Taylor"))
        #expect(!NameParts.same("J. Taylor", "Brock Taylor"))
    }

    @Test("Plain names: honorifics, initials with or without dots, surname-first, joined and split prefixes")
    func plainVariants() {
        for (i, (g, s)) in Self.plain.enumerated() {
            let full = "\(g) \(s)", initial = String(g.prefix(1))
            let all = [full, "\(initial). \(s)", "\(initial) \(s)", "\(s), \(g)", "\(g) Q. \(s)", full.uppercased(), "\(full) Jr."]
                + Self.honorifics.map { "\($0) \(full)" } + ["Mr \(s)", "Dr. \(s)"]
            for a in all { for b in all { #expect(NameParts.same(a, b), "\(a) ≈ \(b)") } }
            let (og, os) = Self.plain[(i + 1) % Self.plain.count]
            #expect(!NameParts.same(full, "\(g) \(os)"), "\(s) vs \(os)")
            #expect(!NameParts.same(full, "\(og) \(s)"), "\(g) vs \(og)")
        }
        // Joined and split writings of one surname.
        for (a, b) in [("Sean O'Brien", "Sean OBrien"), ("Ronald McDonald", "Ronald Mc Donald"), ("Ahmed al-Rashid", "Ahmed Al Rashid"),
                       ("Ahmed al-Rashid", "Ahmed AlRashid"), ("Anne Smith-Jones", "Anne Smith Jones"), ("Jean-Pierre Dupont", "Jean Pierre Dupont"),
                       ("Ludwig van der Rohe", "Ludwig Van Der Rohe"), ("Maria de la Cruz", "De la Cruz, Maria")] {
            #expect(NameParts.same(a, b), "\(a) ≈ \(b)")
        }
        #expect(!NameParts.same("Sean O'Brien", "Sean Brien"))
        #expect(!NameParts.same("Ronald McDonald", "Ronald Donald"))
    }

    @Test("Companies: every legal form aside, the same name words; another word is another company")
    func companies() {
        let bases = ["Acme Holdings", "Kestrova Supplies", "Nordic Timber", "Banco del Sol", "Larkfield Educational Supplies", "Müller Bau"]
        for (i, base) in bases.enumerated() {
            let all = [base, base.uppercased()] + Self.suffixes.map { "\(base) \($0)" } + Self.suffixes.prefix(5).map { "\(base.uppercased()) \($0.uppercased())" }
            for a in all { for b in all { #expect(NameParts.same(a, b), "\(a) ≈ \(b)") } }
            let other = bases[(i + 1) % bases.count]
            for suf in Self.suffixes { #expect(!NameParts.same("\(base) \(suf)", "\(other) \(suf)"), "\(base) vs \(other)") }
            #expect(!NameParts.same("\(base) Ltd", "\(base) Trading Ltd"))
            #expect(CaseMoneyLedger.nameKey("\(base) Pvt Ltd") == CaseMoneyLedger.nameKey(base))
            #expect(CaseMoneyLedger.nameKey("\(base) Ltd") != CaseMoneyLedger.nameKey("\(other) Ltd"))
            #expect(CaseAIUnderstanding.partyKey("\(base) Pty Ltd (****4410)").tokens == CaseAIUnderstanding.partyKey(base).tokens)
        }
        #expect(CaseMoneyLedger.nameKey("Mr. Sean O'Brien") == CaseMoneyLedger.nameKey("O'Brien, Sean"))
        #expect(CaseMoneyLedger.nameKey("Sean O'Brien") != CaseMoneyLedger.nameKey("Shaun O'Brien"))
    }

    @Test("names(in:) reads particles, initials and honorifics in running text")
    func namesInText() {
        for (g, p, s) in Self.people {
            for h in ["", "Dr. ", "Mrs ", "Shri "] {
                let text = "On 5 June, \(h)\(g) \(p) \(s) pleaded guilty."
                let found = VerifiedAnswerComposer.names(in: text)
                #expect(found.contains { NameParts.same($0, "\(g) \(p) \(s)") && NameParts.parse($0).surname == NameParts.words("\(p) \(s)").tokens },
                        "\(text) → \(found)")
            }
            // A particle-led surname alone is a name ("and del Cueto also pleaded").
            let alone = VerifiedAnswerComposer.names(in: "Smith and \(p) \(s) also pleaded")
            if p.first?.isLowercase ?? false { #expect(alone.contains { NameParts.parse($0).surname == NameParts.words("\(p) \(s)").tokens }, "\(p) \(s) → \(alone)") }
        }
        #expect(VerifiedAnswerComposer.names(in: "Bradley J Kerr signed").contains("Bradley J Kerr"))
        #expect(VerifiedAnswerComposer.names(in: "Doctors Carmen Lourdes del Cueto and Roberto Rodriguez pleaded").contains("Carmen Lourdes del Cueto"))
        #expect(VerifiedAnswerComposer.names(in: "Sir Ronald McDonald and Dame Fiona MacLeod met").count == 2)
        #expect(!VerifiedAnswerComposer.names(in: "the van was parked in the den").contains { _ in true })
    }

    @Test("about: a name with particles matches its passage in any writing; another name never does")
    func aboutMatch() {
        for (i, (g, p, s)) in Self.people.enumerated() {
            let passage = "According to the release, Dr. \(g) \(p) \(s), 51, of Miami, pleaded guilty."
            for about in ["\(g) \(p) \(s)", "\(p) \(s)", "Dr \(g) \(p) \(s)", "\(g.uppercased()) \(p.uppercased()) \(s.uppercased())", "\(p) \(s), \(g)"] {
                #expect(VerifiedAnswerComposer.namesInPassage(about, passage), "\(about) in \(passage)")
            }
            let (og, op, os) = Self.people[(i + 1) % Self.people.count]
            #expect(!VerifiedAnswerComposer.namesInPassage("\(g) \(op) \(os)", passage) || (op == p && os == s))
            #expect(!VerifiedAnswerComposer.namesInPassage("\(og) \(p) \(s)", passage) || og == g)
        }
        #expect(VerifiedAnswerComposer.namesInPassage("Ronald McDonald", "paid to Ronald Mc Donald on 3 May"))
        #expect(VerifiedAnswerComposer.namesInPassage("Sean OBrien", "a letter from Sean O'Brien"))
        #expect(VerifiedAnswerComposer.namesInPassage("Ahmed Al Rashid", "Ahmed al-Rashid, director"))
        #expect(VerifiedAnswerComposer.namesInPassage("Kestrova Supplies Pvt. Ltd.", "invoice from Kestrova Supplies"))
        #expect(!VerifiedAnswerComposer.namesInPassage("Priya Ayyar", "Priya Iyer signed the deed"))
        #expect(!VerifiedAnswerComposer.namesInPassage("Omar el Farouq", "Omar al Farouq signed"))
    }

    @Test("Difference classifier: FAIR6 midway plea lists with \"del Cueto\" are a different set (scope); another person is not")
    func classifierSets() {
        typealias D = DifferenceClassifier
        func kind(_ a: String, _ b: String) -> D.Result { D.classify(D.Statement(text: a), D.Statement(text: b)) }
        // FAIR6 midway q2 shape.
        let march = "Dr. Roberto Rodriguez and Dr. Carlos Garrido pleaded guilty in Miami"
        let june = "Dr. Carlos Garrido pleaded guilty in March 2009; additional co-conspirators, Doctors Carmen Lourdes del Cueto and Roberto Rodriguez, also pleaded guilty"
        let r = kind(march, june)
        #expect(r.kind == .scope && r.reason.contains("del Cueto"), "\(r)")
        // Generated: a list of n people with particles, and the same list plus one more, in any order and with honorifics.
        for k in 0..<Self.people.count {
            let a = Self.people[k], b = Self.people[(k + 3) % Self.people.count], c = Self.people[(k + 7) % Self.people.count]
            let short = "\(a.0) \(a.1) \(a.2) and \(b.0) \(b.1) \(b.2) signed"
            let long = "Dr. \(b.0) \(b.1) \(b.2), \(c.0) \(c.1) \(c.2) and Mr \(a.0) \(a.1) \(a.2) signed"
            let res = kind(short, long)
            #expect(res.kind == .scope && res.reason.contains("\(c.1) \(c.2)"), "\(short) | \(long) → \(res)")
            // Negative: the same surname with another given name is another person — no subset, not scope.
            let other = Self.people[(k + 11) % Self.people.count].0
            let swapped = "\(other) \(a.1) \(a.2), \(b.0) \(b.1) \(b.2) and \(c.0) \(c.1) \(c.2) signed"
            #expect(other == a.0 || kind(short, swapped).kind == .genuine, "\(short) | \(swapped)")
        }
        // Companies: the same companies with and without legal forms are one set.
        let x = kind("Acme Holdings Ltd and Nordic Timber AB paid", "Acme Holdings, Nordic Timber and Banco del Sol S.A. paid")
        #expect(x.kind == .scope && x.reason.contains("Banco del Sol"), "\(x)")
    }

    @Test("Money parties: particles stay in the surname; honorifics and legal forms aside; joined writings are one party")
    func moneyParties() {
        let k = CaseAIUnderstanding.partyKey
        #expect(!CaseAIUnderstanding.nameContained(k("Juan Cueto").tokens, k("Juan del Cueto").tokens))
        #expect(!CaseAIUnderstanding.nameContained(k("Ahmed al Rashid").tokens, k("Ahmed el Rashid").tokens))
        #expect(CaseAIUnderstanding.nameContained(k("J del Cueto").tokens, k("Dr. Juan del Cueto").tokens))
        #expect(!CaseAIUnderstanding.nameContained(k("Brock Taylor").tokens, k("Jonathan Taylor").tokens))
        #expect(k("Shri Rajesh Kumar").tokens == k("Rajesh Kumar").tokens)
        #expect(k("Smt. Priya Iyer").tokens == ["priya", "iyer"])
        let d1 = UUID(), d2 = UUID()
        func rec(_ from: String, _ to: String, _ doc: UUID) -> CaseAIRecord {
            CaseAIRecord(kind: .fact, text: "\(from) → \(to): GBP 5,000 (payment)", entityType: CaseAIRecord.moneyType, role: "payment",
                         dateText: "3 March 2026", from: from, to: to, relation: "GBP 5,000", quote: "\(to) GBP 5,000", document: doc, origin: "picture")
        }
        // One payment written with "O'Brien" in one document and "OBrien" in the other: one party, counted once.
        let flows = CaseAIUnderstanding.partyFlows([rec("Acme Holdings Ltd", "Sean O'Brien", d1), rec("ACME HOLDINGS", "Mr Sean OBrien", d2)])
        let sean = flows.first { $0.names.contains("Sean O'Brien") }
        #expect(sean?.names.contains("Mr Sean OBrien") == true && sean?.incoming.count == 1, "\(flows)")
        // Iyer and Ayyar stay two parties.
        let two = CaseAIUnderstanding.partyFlows([rec("Acme Holdings Ltd", "Priya Iyer", d1), rec("Acme Holdings Ltd", "Priya Ayyar", d2)])
        #expect(two.filter { $0.names.contains("Priya Iyer") || $0.names.contains("Priya Ayyar") }.count == 2, "\(two)")
    }

    @Test("Briefing name words skip honorifics and legal forms")
    func briefingWords() {
        let w = CaseLedgerBriefing.nameWords("Shri Rajesh Kumar paid Siemens GmbH and Dame Fiona MacLeod")
        #expect(w.contains("rajesh") && w.contains("siemens") && w.contains("macleod"))
        #expect(!w.contains("shri") && !w.contains("gmbh") && !w.contains("dame"))
    }
}
