//
//  GapReviewE08Tests.swift
//  KalsmritikoshTests
//
//  Gap review 2026-12-12 E08 — tell users which languages the evidence tools can actually handle. Interface, evidence, output
//  language and procedure are four separate lines; each source has a short status (its language, how far exact and meaning
//  search reach it, which languages its scan or recording was read in); the person can confirm the source's language and read
//  it again where the Mac supports it; a search limitation is said before a negative result is relied on; changing the menus'
//  language changes none of the case's jurisdiction, evidence or decisions. The capability facts are those of
//  docs/localization/LANGUAGE_SUPPORT.md.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Gap review E08 — evidence-language status")
struct GapReviewE08Tests {
    static let hindi = "दिल्ली कार्यालय के लेखा विभाग ने मार्च में आपूर्तिकर्ता को दो बार भुगतान किया और बैंक विवरण में दोनों भुगतान दर्ज हैं।"
    static let english = "The supplier invoice INV-2041 was paid on 3 March and again on 17 March, according to the attached bank statement."
    static let mixed = "The Tokyo office forwarded the memo. 東京本社の経理部は三月に支払いを承認しました。 The Shanghai branch replied: 上海分公司已经收到第二笔付款。 Both replies are attached."

    @Test("A Hindi scan: its language, meaning search English only, and whether this Mac reads Hindi scans at all")
    func hindiScan() {
        let off = EvidenceLanguage.status(name: "statement-hi.png", sourceVersionID: UUID(), sample: Self.hindi, kind: .scan,
                                          ocrLanguages: ["en-US"], speechLanguage: "en-US")
        #expect(off.languages.first == "hi" && off.searchLimited)
        #expect(off.lines.contains { $0.contains("Meaning search") && $0.contains("English") })
        #expect(off.lines.contains { $0.contains("Hindi") && $0.contains("not among") }, "a scan language this Mac does not read is not said")
        #expect(off.canRetryInLanguage)
        let on = EvidenceLanguage.status(name: "statement-hi.png", sourceVersionID: UUID(), sample: Self.hindi, kind: .scan,
                                         ocrLanguages: ["en-US", "hi-IN"], speechLanguage: "en-US")
        #expect(!on.lines.contains { $0.contains("not among") })
    }

    @Test("An English attachment is not limited; Japanese and Chinese phrases inside continuous text are found (D4), meaning search still English")
    func englishAndCJK() {
        let en = EvidenceLanguage.status(name: "email.eml", sourceVersionID: UUID(), sample: Self.english, kind: .text,
                                         ocrLanguages: ["en-US"], speechLanguage: "en-US")
        #expect(en.languages.first == "en" && !en.searchLimited)
        let mixed = EvidenceLanguage.status(name: "memo.txt", sourceVersionID: UUID(), sample: Self.mixed, kind: .text,
                                            ocrLanguages: ["en-US"], speechLanguage: "en-US")
        #expect(mixed.hasCJKRun && mixed.searchLimited)
        #expect(mixed.lines.contains { $0.contains("found by their characters") }, "D4: a word inside a Japanese or Chinese run is found by exact search")
        #expect(mixed.lines.contains { $0.contains("Meaning search") }, "meaning search still reaches only English")
    }

    @Test("D2/D8: the case's country language comes first for scans and recordings; a recording in another language says it was read in the case's language first")
    func caseLanguageFirst() {
        let langs = VisionOCR.languages(system: ["en-GB", "de-DE"], confirmed: ["fr"], supported: ["en-US", "hi-IN", "de-DE", "fr-FR"],
                                        caseLanguages: ReadingLanguages.forCountry("IN"))
        #expect(langs == ["hi-IN", "en-US", "de-DE", "fr-FR"], "\(langs)")
        let speech = SpeechTranscriber.languageCandidates(caseLanguages: ReadingLanguages.forCountry("IN"), system: ["en-GB"]).map(\.identifier)
        #expect(speech.first == "hi-IN" && speech.contains("en-GB"), "\(speech)")
        let rec = EvidenceLanguage.status(name: "call.m4a", sourceVersionID: UUID(), sample: Self.hindi, kind: .recording,
                                          ocrLanguages: ["en-US"], speechLanguage: "en-US")
        #expect(rec.lines.contains { $0.contains("case's language first") }, "\(rec.lines)")
    }

    @Test("The person's confirmation wins over detection, is kept by source, and adds the language to scan reading where Vision has it")
    func confirmation() {
        let d = UserDefaults(suiteName: "GapReviewE08-\(UUID().uuidString)") ?? .standard
        let v = UUID()
        EvidenceLanguageStore.confirm("hi", for: v, d)
        #expect(EvidenceLanguageStore.confirmed(v, d) == "hi")
        let s = EvidenceLanguage.status(name: "scan.png", sourceVersionID: v, sample: "", kind: .scan, ocrLanguages: ["en-US"],
                                        speechLanguage: "en-US", confirmed: EvidenceLanguageStore.confirmed(v, d))
        #expect(s.languages == ["hi"] && s.confirmed)
        #expect(s.lines.first?.contains("confirmed") == true)
        let langs = VisionOCR.languages(system: ["en-GB"], confirmed: ["hi", "xx"], supported: ["en-US", "hi-IN", "fr-FR"])
        #expect(langs == ["en-US", "hi-IN"], "\(langs)")
        EvidenceLanguageStore.confirm(nil, for: v, d)
        #expect(EvidenceLanguageStore.confirmed(v, d) == nil)
    }

    @Test("Four separate lines: menus, evidence, reports and procedure; a search limitation is stated before a negative result")
    func caseLinesAndNegative() {
        let hi = EvidenceLanguage.status(name: "a.png", sourceVersionID: UUID(), sample: Self.hindi, kind: .scan, ocrLanguages: ["en-US"], speechLanguage: "en-US")
        let en = EvidenceLanguage.status(name: "b.eml", sourceVersionID: UUID(), sample: Self.english, kind: .text, ocrLanguages: ["en-US"], speechLanguage: "en-US")
        let lines = EvidenceLanguage.caseLines(interface: .de, output: .en, procedure: "General workflow", sources: [hi, en])
        #expect(lines.count == 4)
        #expect(lines[0].contains("Deutsch") && lines[2].contains("English") && lines[3].contains("General workflow"))
        #expect(lines[1].contains("Hindi") && lines[1].contains("English"))
        let limits = EvidenceLanguage.negativeResultLimits([hi, en])
        #expect(limits.contains { $0.contains("a.png") }, "the limitation is not said before a negative result")
        #expect(!limits.contains { $0.contains("b.eml") })
        #expect(EvidenceLanguage.negativeResultLimits([en]).isEmpty)
    }

    @Test("Changing the menus' language changes no source status, confirmation, case context or procedure")
    func interfaceLanguageChangesNothing() {
        let d = UserDefaults(suiteName: "GapReviewE08b-\(UUID().uuidString)") ?? .standard
        let v = UUID()
        EvidenceLanguageStore.confirm("hi", for: v, d)
        let context = ProcedureLoader.pinned(CaseContextProposal(personaID: "lawyer", assignmentID: CaseAssignmentCatalog.defaultID(forPersona: "lawyer"), country: "IN"))
        func facts(_ lang: AppLanguage) -> [String] {
            L10n.withLanguage(lang) {
                let s = EvidenceLanguage.status(name: "a.png", sourceVersionID: v, sample: Self.hindi, kind: .scan, ocrLanguages: ["en-US"],
                                                speechLanguage: "en-US", confirmed: EvidenceLanguageStore.confirmed(v, d))
                return s.languages + ["\(s.searchLimited)", "\(s.hasCJKRun)", "\(s.kind)"]
            }
        }
        #expect(facts(.en) == facts(.hi) && facts(.en) == facts(.ja))
        _ = InterfaceLanguage.choose(.fr, d)
        #expect(EvidenceLanguageStore.confirmed(v, d) == "hi")
        #expect(ProcedureLoader.pinned(context) == context)
    }

    @Test("Wiring: the Evidence tab shows the status beside each source with Confirm and Retry; Search states the limitation when nothing is found")
    func wiring() {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        func src(_ p: String) -> String { (try? String(contentsOf: root.appendingPathComponent(p), encoding: .utf8)) ?? "" }
        let views = src("Kalsmritikosh/UI/EvidenceLanguageViews.swift")
        #expect(views.contains("EvidenceLanguageStore.confirm") && views.contains(".retryReading"))
        #expect(src("Kalsmritikosh/UI/CaseFileView.swift").contains("CaseEvidenceLanguageSection("))
        #expect(src("Kalsmritikosh/UI/CaseSearchPanel.swift").contains("negativeResultLimits"))
    }
}
