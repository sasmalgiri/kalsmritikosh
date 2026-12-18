//
//  CaseTerminology.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner request 2026-12-18 ("each country should have its own local idioms and naming so they feel it's their regular
//  environment"; the owner chose local professional terms for twelve countries: IN GB US CA AU IE SG AE DE FR ES BR) —
//  a country terminology glossary: stable concept IDs → the local official term of each country, with accepted aliases
//  (Language and Country instructions 2026-12-10 §1 "a shared terminology glossary linked to … concept IDs", §2.3 "Offer
//  official local terms alongside translated explanations", §3 "local terms and accepted aliases").
//
//  • The country is the CASE's recorded country (never the display language, the device region, IP, GPS or currency).
//  • A case with no country, "international", "unspecified" or a country not in the twelve keeps the neutral word.
//  • The official term is kept in its original form; the generic word around it comes from the existing catalogues.
//    English interface + an English-language term: the term takes the generic word's place where the label holds it
//    ("Lawyer or litigation support" → "Attorney or litigation support" in a US case); anywhere else the term follows the
//    translated word in brackets ("numéro d'identification (Aadhaar / PAN)"). Display only: nothing stored changes.
//  • STATUS: machine-drafted, not reviewed by a local professional (owner 2026-12-12 waived human review; disclosed on
//    screen, never hidden). Pure value code; no I/O.
//

import Foundation

public nonisolated enum CaseTerminology {

    /// The glossary's review status. Every entry is a machine draft until a practitioner of that country reviews it.
    public enum Status: String, Sendable {
        /// Drafted by the agent from public naming conventions; NOT reviewed by a local professional.
        case machineDrafted
        /// Reviewed by a practising professional of the country (none yet).
        case professionallyReviewed
    }

    /// The glossary as a whole: its edition and status (shown with the case's context; recorded with this note).
    public static let edition = "2026.12-draft.1"
    public static let status: Status = .machineDrafted

    /// The countries the glossary covers (ISO 3166-1 alpha-2).
    public static let countries: [String] = ["IN", "GB", "US", "CA", "AU", "IE", "SG", "AE", "DE", "FR", "ES", "BR"]

    /// The language a country's terms are written in (the language the term is official in, for these twelve).
    public static func termLanguage(country: String) -> String {
        switch country {
        case "DE": return "de"
        case "FR": return "fr"
        case "ES": return "es"
        case "BR": return "pt"
        default: return "en"
        }
    }

    // MARK: Concepts

    /// A professional concept the app shows, by stable ID (the rawValue never changes).
    public enum Concept: String, Sendable, CaseIterable {
        case lawyer, policeReport, lineOfEnquiry, personalID, companyRegistry, companyNumber, taxID, bankStatement, bankAccount, court

        /// The neutral English words of the concept, singular then plural, that an English label may hold and a local
        /// English term may take the place of. Empty: the term never replaces anything and always follows the label
        /// in brackets (identifier schemes, registries and courts name something more specific than the label).
        public var englishWords: (singular: String, plural: String)? {
            switch self {
            case .lawyer: return ("lawyer", "lawyers")
            case .policeReport: return ("police report", "police reports")
            case .lineOfEnquiry: return ("line of enquiry", "lines of enquiry")
            case .bankStatement: return ("bank statement", "bank statements")
            case .bankAccount: return ("account number", "account numbers")
            case .personalID, .companyRegistry, .companyNumber, .taxID, .court: return nil
            }
        }
    }

    /// One country's term for a concept.
    public struct Term: Sendable, Equatable {
        /// The official or everyday local term, in its original form ("FIR", "Companies House", "boletim de ocorrência").
        public let term: String
        /// Its plural where it is a countable word that is not just term + "s".
        public let plural: String?
        /// Other names accepted for the same thing (searching, recognising what a person types).
        public let aliases: [String]

        public init(_ term: String, plural: String? = nil, aliases: [String] = []) {
            self.term = term; self.plural = plural; self.aliases = aliases
        }

        public var pluralForm: String { plural ?? term + "s" }
    }

    /// The term of `concept` in `country`; nil for a country the glossary does not cover (or no country).
    public static func term(_ concept: Concept, country: String?) -> Term? {
        guard let country, CaseCountry.isISOCode(country) else { return nil }
        return glossary[concept]?[country]
    }

    // MARK: Display

    /// The label a person reads: `generic` (the label already in the interface language, from the catalogue) with the
    /// case's local term. `pattern` is the catalogue's "%1$@ (%2$@)" (full-width brackets in Chinese and Japanese).
    /// - No term (no country, international, unspecified, not one of the twelve): `generic`, unchanged.
    /// - The label already holds the term: unchanged.
    /// - English interface and an English term: the term takes the place of the concept's neutral word ("Lawyer or
    ///   litigation support" → "Attorney or litigation support"), keeping a leading capital.
    /// - Otherwise: "generic (term)"; a trailing "…" stays at the end ("Import bank statement (extrato bancário)…").
    public static func label(_ concept: Concept, generic: String, country: String?, language: String,
                             pattern: String = "%1$@ (%2$@)") -> String {
        guard let t = term(concept, country: country), let country else { return generic }
        if contains(generic, t.term) || contains(generic, t.pluralForm) { return generic }
        if baseLanguage(language) == "en", termLanguage(country: country) == "en", let words = concept.englishWords,
           let replaced = replace(in: generic, singular: words.singular, plural: words.plural, with: t) {
            return replaced
        }
        let ellipsis = generic.hasSuffix("…")
        let body = ellipsis ? String(generic.dropLast()) : generic
        let filled = pattern.replacingOccurrences(of: "%1$@", with: body).replacingOccurrences(of: "%2$@", with: t.term)
        return filled + (ellipsis ? "…" : "")
    }

    /// "pt-BR" → "pt", "zh_Hans" → "zh", "EN" → "en".
    public static func baseLanguage(_ language: String) -> String {
        let t = language.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return String(t.split(whereSeparator: { $0 == "-" || $0 == "_" }).first ?? "en")
    }

    static func contains(_ text: String, _ term: String) -> Bool {
        text.range(of: term, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    /// The label with the concept's neutral word (plural first, as it is the longer) replaced by the term, matched as
    /// whole words, case-insensitively; a capital at the start of the match is kept. nil when the label has neither.
    static func replace(in text: String, singular: String, plural: String, with t: Term) -> String? {
        for (word, local) in [(plural, t.pluralForm), (singular, t.term)] {
            let pattern = "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: word) + "(?![\\p{L}\\p{N}])"
            guard let r = text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) else { continue }
            let found = text[r]
            var shown = local
            // "Lawyer …" → "Attorney …"; an acronym or a capitalised term ("FIR", "Garda report") stays as written.
            if let first = found.first, first.isUppercase, let l = shown.first, l.isLowercase {
                shown = l.uppercased() + shown.dropFirst()
            }
            return text.replacingCharacters(in: r, with: shown)
        }
        return nil
    }

    // MARK: The glossary (machine-drafted, not reviewed by a local professional)

    public static let glossary: [Concept: [String: Term]] = [
        .lawyer: [
            "IN": Term("advocate", aliases: ["lawyer", "vakil"]),
            "GB": Term("solicitor", aliases: ["barrister", "counsel", "lawyer"]),
            "US": Term("attorney", aliases: ["lawyer", "counsel", "attorney-at-law"]),
            "CA": Term("lawyer", aliases: ["barrister and solicitor", "counsel", "avocat"]),
            "AU": Term("lawyer", aliases: ["solicitor", "barrister"]),
            "IE": Term("solicitor", aliases: ["barrister", "counsel"]),
            "SG": Term("lawyer", aliases: ["advocate and solicitor"]),
            "AE": Term("advocate", aliases: ["legal consultant", "lawyer"]),
            "DE": Term("Rechtsanwalt", plural: "Rechtsanwälte", aliases: ["Rechtsanwältin", "Anwalt"]),
            "FR": Term("avocat", aliases: ["avocate"]),
            "ES": Term("abogado", aliases: ["abogada", "letrado"]),
            "BR": Term("advogado", aliases: ["advogada"]),
        ],
        .policeReport: [
            "IN": Term("FIR", plural: "FIRs", aliases: ["First Information Report", "police complaint"]),
            "GB": Term("crime report", aliases: ["crime reference number", "police report"]),
            "US": Term("police report", aliases: ["incident report"]),
            "CA": Term("police report", aliases: ["occurrence report"]),
            "AU": Term("police report", aliases: ["event number"]),
            "IE": Term("Garda report", aliases: ["PULSE incident number"]),
            "SG": Term("police report"),
            "AE": Term("police report", aliases: ["police case"]),
            "DE": Term("Strafanzeige", plural: "Strafanzeigen", aliases: ["Anzeige"]),
            "FR": Term("plainte", aliases: ["dépôt de plainte", "procès-verbal"]),
            "ES": Term("denuncia", aliases: ["atestado"]),
            "BR": Term("boletim de ocorrência", plural: "boletins de ocorrência", aliases: ["B.O."]),
        ],
        .lineOfEnquiry: [
            "IN": Term("line of investigation", plural: "lines of investigation"),
            "GB": Term("line of enquiry", plural: "lines of enquiry"),
            "US": Term("investigative lead", aliases: ["line of inquiry"]),
            "CA": Term("line of inquiry", plural: "lines of inquiry"),
            "AU": Term("line of inquiry", plural: "lines of inquiry", aliases: ["line of enquiry"]),
            "IE": Term("line of enquiry", plural: "lines of enquiry"),
            "SG": Term("line of investigation", plural: "lines of investigation"),
            "AE": Term("line of investigation", plural: "lines of investigation"),
            "DE": Term("Ermittlungsansatz", plural: "Ermittlungsansätze"),
            "FR": Term("piste d'enquête", plural: "pistes d'enquête"),
            "ES": Term("línea de investigación", plural: "líneas de investigación"),
            "BR": Term("linha de investigação", plural: "linhas de investigação"),
        ],
        .personalID: [
            "IN": Term("Aadhaar / PAN", aliases: ["Aadhaar number", "PAN"]),
            "GB": Term("National Insurance number", aliases: ["NI number", "NINO"]),
            "US": Term("SSN", aliases: ["Social Security number"]),
            "CA": Term("SIN", aliases: ["Social Insurance Number"]),
            "AU": Term("TFN", aliases: ["tax file number"]),
            "IE": Term("PPS number", aliases: ["PPSN"]),
            "SG": Term("NRIC / FIN", aliases: ["NRIC number"]),
            "AE": Term("Emirates ID"),
            "DE": Term("Steuer-ID", aliases: ["Steueridentifikationsnummer", "Personalausweisnummer"]),
            "FR": Term("numéro fiscal", aliases: ["NIR", "numéro de sécurité sociale"]),
            "ES": Term("NIF / NIE", aliases: ["DNI"]),
            "BR": Term("CPF"),
        ],
        .companyRegistry: [
            "IN": Term("Registrar of Companies (MCA)", aliases: ["ROC", "MCA21"]),
            "GB": Term("Companies House"),
            "US": Term("Secretary of State", aliases: ["state business registry"]),
            "CA": Term("Corporations Canada", aliases: ["provincial corporate registry"]),
            "AU": Term("ASIC"),
            "IE": Term("CRO", aliases: ["Companies Registration Office"]),
            "SG": Term("ACRA"),
            "AE": Term("DED (trade licence)", aliases: ["Department of Economy and Tourism", "free zone authority"]),
            "DE": Term("Handelsregister"),
            "FR": Term("RCS / Infogreffe"),
            "ES": Term("Registro Mercantil"),
            "BR": Term("Junta Comercial"),
        ],
        .companyNumber: [
            "IN": Term("CIN", aliases: ["Corporate Identification Number"]),
            "GB": Term("company number", aliases: ["registered number", "CRN"]),
            "US": Term("EIN", aliases: ["state file number"]),
            "CA": Term("BN", aliases: ["business number", "corporation number"]),
            "AU": Term("ACN / ABN"),
            "IE": Term("CRO number"),
            "SG": Term("UEN"),
            "AE": Term("trade licence number"),
            "DE": Term("HRB", aliases: ["HRA", "Handelsregisternummer"]),
            "FR": Term("SIREN", aliases: ["SIRET"]),
            "ES": Term("CIF", aliases: ["NIF"]),
            "BR": Term("CNPJ"),
        ],
        .taxID: [
            "IN": Term("GSTIN / PAN"),
            "GB": Term("VAT number", aliases: ["UTR"]),
            "US": Term("EIN / TIN"),
            "CA": Term("GST/HST number"),
            "AU": Term("ABN"),
            "IE": Term("VAT number"),
            "SG": Term("GST registration number"),
            "AE": Term("TRN", aliases: ["Tax Registration Number"]),
            "DE": Term("USt-IdNr.", aliases: ["Steuernummer"]),
            "FR": Term("numéro de TVA"),
            "ES": Term("NIF"),
            "BR": Term("CNPJ / CPF"),
        ],
        .bankStatement: [
            "IN": Term("bank statement or passbook", plural: "bank statements or passbooks", aliases: ["passbook"]),
            "GB": Term("bank statement"),
            "US": Term("bank statement"),
            "CA": Term("bank statement"),
            "AU": Term("bank statement"),
            "IE": Term("bank statement"),
            "SG": Term("bank statement"),
            "AE": Term("bank statement"),
            "DE": Term("Kontoauszug", plural: "Kontoauszüge"),
            "FR": Term("relevé bancaire", plural: "relevés bancaires", aliases: ["relevé de compte"]),
            "ES": Term("extracto bancario", plural: "extractos bancarios"),
            "BR": Term("extrato bancário", plural: "extratos bancários"),
        ],
        .bankAccount: [
            "IN": Term("account number and IFSC", plural: "account numbers and IFSCs"),
            "GB": Term("account number and sort code", plural: "account numbers and sort codes"),
            "US": Term("account and routing number", plural: "account and routing numbers"),
            "CA": Term("account, transit and institution number", plural: "account, transit and institution numbers"),
            "AU": Term("BSB and account number", plural: "BSB and account numbers"),
            "IE": Term("IBAN"),
            "SG": Term("account number"),
            "AE": Term("IBAN"),
            "DE": Term("IBAN"),
            "FR": Term("IBAN", aliases: ["RIB"]),
            "ES": Term("IBAN"),
            "BR": Term("agência e conta", aliases: ["chave Pix"]),
        ],
        .court: [
            "IN": Term("High Court / District Court"),
            "GB": Term("Crown Court / County Court / tribunal"),
            "US": Term("state or federal court"),
            "CA": Term("superior or provincial court"),
            "AU": Term("Federal, Supreme or District Court"),
            "IE": Term("High Court / Circuit Court / District Court"),
            "SG": Term("High Court / State Courts"),
            "AE": Term("Court of First Instance"),
            "DE": Term("Amtsgericht / Landgericht"),
            "FR": Term("tribunal judiciaire"),
            "ES": Term("Juzgado de Primera Instancia"),
            "BR": Term("Vara / Tribunal de Justiça"),
        ],
    ]
}
