//
//  CaseJobExpansionGenealogist.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Appendix A — the genealogist's eight expansion jobs, in professional order, with the Mac's completion rule
//  (WCJobDefinitionsData). Same-name candidates stay distinct until a reviewed decision joins them (the pilot's rule);
//  family tradition is attributed information, never a proven fact; a question is answered only when no material
//  conflict or search gap remains.
//

import Foundation

extension CaseJobCatalog {

    static let genealogistExpansion: [CaseJobDefinition] = [
        // A candidate profile built from cited records; tradition attributed; the matches it rests on are reviewed
        // decisions that can be undone (a profile cannot rest on two people kept distinct).
        CaseJobDefinition("gen.ancestor-profile", .genealogist, order: 5, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("name", .text, required: true), CaseJobField("datedFacts", .longText, required: true),
            CaseJobField("residences", .longText), CaseJobField("occupation", .text), CaseJobField("associates", .longText),
            CaseJobField("relatives", .longText), CaseJobField("sources", .records, required: true, recordsOf: ["gen.originals"]),
            CaseJobField("matches", .records, recordsOf: ["gen.same-person"]),
            CaseJobField("familyTradition", .longText), CaseJobField("traditionToldBy", .text),
            CaseJobField("uncertainty", .longText, required: true),
            CaseJobField("profileStatus", .choice, required: true, choices: ["candidateProfile", "reviewedProfile"]),
        ], citations: .required, title: "name", open: CaseJobCondition("profileStatus", ["candidateProfile"])),
        // One assertion of one source: the source, the informant and the timing; a derivative names what it repeats.
        CaseJobDefinition("gen.source-analysis", .genealogist, order: 6, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("item", .evidence, required: true), CaseJobField("assertion", .longText, required: true),
            CaseJobField("sourceClass", .choice, required: true, choices: ["original", "derivative", "authored"]),
            CaseJobField("repeats", .evidence, when: CaseJobCondition("sourceClass", ["derivative"])),
            CaseJobField("informant", .text, required: true),
            CaseJobField("informationClass", .choice, required: true, choices: ["primary", "secondary", "undetermined"]),
            CaseJobField("day", .day), CaseJobField("describedOn", .day), CaseJobField("reasons", .longText, required: true),
        ], citations: .required, title: "assertion", open: CaseJobCondition("informationClass", ["undetermined"])),
        // Families, places and events on a timeline; a suggested relationship waits for review.
        chronology("gen.family-lines", .genealogist, order: 8, [
            CaseJobField("person", .text, required: true),
            CaseJobField("eventKind", .choice, required: true, choices: familyEvents),
            CaseJobField("place", .text, required: true), CaseJobField("jurisdictionThen", .text),
            CaseJobField("relationship", .text),
            CaseJobField("relationshipStatus", .choice, required: true, choices: ["established", "suggested"]),
        ], open: CaseJobCondition("relationshipStatus", ["suggested"])),
        // A correlation row: how one record bears on the exact question, who said it, and whether it is independent.
        CaseJobDefinition("gen.evidence-notes", .genealogist, order: 9, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("question", .text, required: true), CaseJobField("item", .evidence, required: true),
            CaseJobField("pageOrTimecode", .text, required: true), CaseJobField("saidBy", .text, required: true),
            CaseJobField("excerpt", .longText, required: true), CaseJobField("bearsOn", .longText, required: true),
            CaseJobField("bearing", .choice, required: true, choices: ["supportsAnswer", "contradictsAnswer", "neutralToAnswer"]),
            CaseJobField("independence", .choice, required: true, choices: ["independentRecord", "sharesInformant", "unknownIndependence"]),
            CaseJobField("sharesWith", .records, when: CaseJobCondition("independence", ["sharesInformant"]), recordsOf: ["gen.evidence-notes"]),
        ], citations: .optional, title: "excerpt", open: CaseJobCondition("independence", ["unknownIndependence"])),
        // Indirect routes where direct records are sparse; the reasoning logged; an incomplete result kept open.
        CaseJobDefinition("gen.methods", .genealogist, order: 11, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("question", .longText, required: true),
            CaseJobField("method", .choice, required: true, choices: ["clusterResearch", "collateralRelatives", "neighbours", "witnesses", "other"]),
            CaseJobField("whyThisMethod", .longText, required: true), CaseJobField("peopleInvestigated", .longText, required: true),
            CaseJobField("searches", .records, recordsOf: ["gen.research-log"]), CaseJobField("reasoningLog", .longText, required: true),
            CaseJobField("workingAssumptions", .longText), CaseJobField("conclusion", .longText),
        ], citations: .optional, title: "question", open: CaseJobCondition("conclusion", [""])),
        // A move tested against dated local evidence; what cannot be known about intentions written down.
        causal("gen.migration", .genealogist, order: 12, [
            CaseJobField("fromPlace", .text, required: true), CaseJobField("toPlace", .text, required: true),
            CaseJobField("dateAsWritten", .text, required: true), CaseJobField("day", .day),
            CaseJobField("certainty", .choice, required: true, choices: certainty), CaseJobField("timeZone", .text, required: true),
            CaseJobField("localEvidence", .evidence, required: true),
            CaseJobField("motiveKind", .choice, required: true, choices: ["localCircumstance", "personalIntention"]),
            CaseJobField("ownWords", .evidence), CaseJobField("intentionsUncertainty", .longText, required: true),
        ]),
        // The next archive, missing record or candidate to test, tied to the research question; a stop says why.
        actions("gen.to-do", .genealogist, order: 13, [
            CaseJobField("researchQuestion", .records, required: true, recordsOf: ["gen.research-plan"]),
            CaseJobField("target", .choice, required: true, choices: ["archiveToVisit", "missingRecord", "candidateToTest"]),
            CaseJobField("priority", .choice, required: true, choices: ["firstPriority", "nextPriority", "laterPriority"]),
            CaseJobField("stopReason", .choice, choices: ["searchDone", "furtherWorkUnlikely", "accessLimit"], when: CaseJobCondition("status", ["resolved"])),
            CaseJobField("accessLimitNote", .longText, when: CaseJobCondition("stopReason", ["accessLimit"])),
        ]),
        // Did the work answer the question? Unresolved while a material conflict or a search gap remains.
        review("gen.to-do-review", .genealogist, order: 15, of: "gen.to-do", [
            CaseJobField("researchQuestion", .records, required: true, recordsOf: ["gen.research-plan"]),
            CaseJobField("answerStatus", .choice, required: true, choices: ["answered", "unresolved"]),
            CaseJobField("openConflicts", .records, recordsOf: ["gen.conflicts"]), CaseJobField("searchGaps", .longText),
            CaseJobField("whatWouldChangeIt", .longText, required: true),
        ]),
    ]

    static let familyEvents = ["birth", "baptism", "marriage", "residence", "childBirth", "death", "burial", "other"]
}

extension CaseExpansionRules {

    /// Whole years from one day to a later one (nil unless both are days and in order).
    public static func yearsBetween(_ from: String?, _ to: String?) -> Int? {
        guard let a = from.flatMap(dayDate), let b = to.flatMap(dayDate), a <= b else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return cal.dateComponents([.year], from: a, to: b).year
    }

    /// Whole days from one day to another (negative when the second is earlier).
    public static func daysBetween(_ from: String?, _ to: String?) -> Int? {
        guard let a = from.flatMap(dayDate), let b = to.flatMap(dayDate) else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return cal.dateComponents([.day], from: a, to: b).day
    }

    static func dayDate(_ s: String) -> Date? {
        guard CaseJobRules.isDay(s) else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd"
        return f.date(from: s)
    }

    /// Events of a person that cannot happen after their death (a burial can) or before their birth.
    public static func lifeEventProblem(_ v: [String: String], _ others: [[String: String]]) -> CaseJobProblem? {
        guard let day = day(v, "day"), let kind = v["eventKind"] else { return nil }
        let person = (v["person"] ?? "").lowercased().trimmingCharacters(in: .whitespaces)
        let same = others.filter { ($0["person"] ?? "").lowercased().trimmingCharacters(in: .whitespaces) == person }
        let deaths = same.filter { $0["eventKind"] == "death" }.compactMap { $0["day"] }.filter(CaseJobRules.isDay)
        let births = same.filter { ["birth", "baptism"].contains($0["eventKind"] ?? "") }.compactMap { $0["day"] }.filter(CaseJobRules.isDay)
        if !["death", "burial"].contains(kind), deaths.contains(where: { $0 < day }) { return CaseJobProblem("day", "gen.eventAfterDeath") }
        if kind == "death", same.contains(where: { !["death", "burial"].contains($0["eventKind"] ?? "") && ($0["day"] ?? "") > day && CaseJobRules.isDay($0["day"] ?? "") }) {
            return CaseJobProblem("day", "gen.eventAfterDeath")
        }
        if !["birth", "baptism"].contains(kind), births.contains(where: { $0 > day }) { return CaseJobProblem("day", "gen.eventBeforeBirth") }
        return nil
    }

    static func genealogistRules(_ jobID: String, _ v: [String: String]) -> [CaseJobProblem] {
        switch jobID {
        case "gen.ancestor-profile":
            // Family tradition is kept as attributed information: who told it.
            return !blank(v, "familyTradition") && blank(v, "traditionToldBy") ? [CaseJobProblem("traditionToldBy", "gen.traditionNeedsAttribution")] : []
        case "gen.source-analysis":
            // A derivative repeats another record, not itself.
            let item = Set(CaseJobRules.ids(v["item"]))
            return CaseJobRules.ids(v["repeats"]).contains(where: item.contains) ? [CaseJobProblem("repeats", "gen.repeatsItself")] : []
        case "gen.methods":
            // A conclusion rests on the searches logged for it.
            return !blank(v, "conclusion") && blank(v, "searches") ? [CaseJobProblem("searches", "gen.conclusionNeedsSearches")] : []
        case "gen.migration":
            // An intention is established only from the person's own words.
            let intention = v["motiveKind"] == "personalIntention" && v["determination"] == "established"
            return intention && blank(v, "ownWords") ? [CaseJobProblem("ownWords", "gen.intentionNeedsOwnWords")] : []
        case "gen.to-do-review":
            return v["answerStatus"] == "answered" && !blank(v, "searchGaps") ? [CaseJobProblem("answerStatus", "gen.searchGapRemains")] : []
        default: return []
        }
    }
}
