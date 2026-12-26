//
//  WCJobDefinitionTests.swift
//  KalsmritikoshTests
//
//  CS1 (owner instructions 2026-12-10, Deep Engineering §1 and §9 row 1) — the
//  Work Center's job workflows come from EXPLICIT definitions with stable IDs:
//   • every one of the 168 matrix jobs (and every launchable job) has one;
//   • resolving a job in English, a pseudo-locale and ten other interface
//     variants gives identical operation IDs, field types, choice IDs, gate
//     operands and destinations (168 × 11 variants + the pseudo-locale);
//   • a translated choice still opens its gate; display text never does;
//   • a changed label or punctuation never changes routing or input type;
//   • the English resolution reproduces the baseline fixture captured at
//     1db4bcef, except the one recorded correction;
//   • an old run keeps its definition revision, its numbered documents and
//     its confirmations on their original operations; an ambiguous mapping
//     offers a new run instead of moving confirmations; migration v233.
//

import Foundation
import Testing
@testable import Kalsmritikosh

// MARK: - Shared helpers

nonisolated enum WCTestSupport {

    static let matrixURL = WCFixtureIO.repoRoot()
        .appendingPathComponent("docs/owner-instructions-2026-12-10/Persona_Job_Change_Matrix.csv")
    static let correctionsURL = WCFixtureIO.repoRoot()
        .appendingPathComponent("docs/owner-instructions-2026-12-10/data/wc-job-corrections.json")

    /// Minimal RFC-4180 reader (quoted fields may hold commas, quotes and newlines).
    static func parseCSV(_ text: String) -> [[String]] {
        var rows: [[String]] = [], row: [String] = [], field = "", inQuotes = false
        var i = text.startIndex
        while i < text.endIndex {
            let c = text[i]
            if inQuotes {
                if c == "\"" {
                    let next = text.index(after: i)
                    if next < text.endIndex && text[next] == "\"" { field.append("\""); i = next } else { inQuotes = false }
                } else { field.append(c) }
            } else {
                switch c {
                case "\"": inQuotes = true
                case ",": row.append(field); field = ""
                case "\n": row.append(field); rows.append(row); row = []; field = ""
                case "\r": break
                default: field.append(c)
                }
            }
            i = text.index(after: i)
        }
        if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
        return rows
    }

    /// The owner's 168 stable job IDs, in matrix order.
    static let matrixJobIDs: [String] = {
        guard let text = try? String(contentsOf: matrixURL, encoding: .utf8) else { return [] }
        let rows = parseCSV(text)
        guard let header = rows.first, let idx = header.firstIndex(of: "Stable job ID") else { return [] }
        return rows.dropFirst().filter { $0.count > idx }.map { $0[idx] }
    }()

    static func correctedJobIDs() throws -> Set<String> {
        let data = try Data(contentsOf: correctionsURL)
        let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        return Set(obj.keys)
    }

    /// The interface variants: English + the ten other target languages (sample
    /// substitutions, not translations) + a hostile pseudo-locale that brackets,
    /// lengthens, changes punctuation and injects the English words the old
    /// factory used to infer types and destinations ("date range", "custody"…).
    static let variants: [(String, WCTextSource)] = [
        ("en", .english),
        ("de", WCTextSource { _, e in "„\(e)“ — Datum, Zeitraum (Bereich); Verwahrungskette." }),
        ("es", WCTextSource { _, e in "⟪" + String(e.reversed()) + "⟫" }),
        ("fr", WCTextSource { _, e in "« " + e.replacingOccurrences(of: "?", with: " ?").replacingOccurrences(of: ";", with: " ;") + " »" }),
        ("hi", WCTextSource { _, e in "हिन्दी: \(e) ।" }),
        ("it", WCTextSource { _, e in "IT·\(e) (data; intervallo)" }),
        ("ja", WCTextSource { _, e in
            "【" + e.replacingOccurrences(of: ".", with: "。").replacingOccurrences(of: ",", with: "、")
                .replacingOccurrences(of: ";", with: "；") + "】" }),
        ("ko", WCTextSource { _, e in "한국어: \(e)" }),
        ("pt-BR", WCTextSource { _, e in "PT: \(e) — data, intervalo" }),
        ("zh-Hans", WCTextSource { _, e in "简体：\(e)" }),
        ("zh-Hant", WCTextSource { _, e in "繁體：\(e)" }),
    ]
    static let pseudo = WCTextSource { _, e in
        "⟦" + e.uppercased().replacingOccurrences(of: ".", with: "!").replacingOccurrences(of: ",", with: ";")
            + "; date range; custody; flow; reconcile; split; here ~~~~~~⟧"
    }

    /// Everything about a resolved definition EXCEPT the words the person reads.
    static func signature(_ d: WCWorkflowDefinition) -> String {
        var parts = ["def=\(d.defID) rev=\(d.revision) job=\(d.jobID ?? "-") persona=\(d.personaID ?? "-") doc=\(d.documentationID ?? "-")"
                     + " completion=\(d.completion.map { "\($0.kind.rawValue):\($0.operation):\($0.docType ?? "-")" } ?? "-")"]
        for op in d.operations {
            parts.append("op \(op.seq) id=\(op.operationID ?? "-") key=\(op.key) dest=\(op.launchesSurface ?? "-") posts=\(op.postsDocType ?? "-")")
            for f in op.fields {
                parts.append("  field \(f.key) type=\(f.kind.rawValue) required=\(f.required) must=\(f.mustEqual ?? "-")"
                             + " choices=\(f.choices.map(\.id)) legacy=\(f.choices.map(\.legacyValues))")
            }
            for g in op.gates { parts.append("  gate \(g.rule) eq=\(g.equivalentValues)") }
        }
        return parts.joined(separator: "\n")
    }

    /// Every string the person reads in a resolved definition (non-empty).
    static func displayStrings(_ d: WCWorkflowDefinition) -> [String] {
        var out = [d.name, d.persona, d.purpose]
        for op in d.operations {
            out += [op.title, op.hint]
            for f in op.fields { out += [f.label, f.help, f.placeholder] + f.choices.map(\.label) }
            out += op.gates.map(\.reason)
        }
        return out.filter { !$0.isEmpty }
    }

    /// The baseline's canonical shape of a resolved English definition.
    static func fixtureShape(_ d: WCWorkflowDefinition, like base: WCFixtureJob) -> WCFixtureJob {
        WCFixtureJob(
            jobID: d.jobID ?? "", persona: d.personaID ?? "", defID: d.defID, name: d.name,
            // The profession label is display text, not routing: since CS3b it is the chooser's own name ("Forensic accountant",
            // not the baseline's code name "Forensicaccountant"). It is checked against the chooser in `professionLabels`.
            definitionPersona: base.definitionPersona, purpose: d.purpose, source: base.source,
            documentationIDByTitle: d.documentationID,
            operations: d.operations.map { op in
                WCFixtureJob.Operation(
                    seq: op.seq, key: op.key, title: op.title, hint: op.hint,
                    postsDocType: op.postsDocType, launchesSurface: op.launchesSurface,
                    fields: op.fields.map { f in
                        // A stored choice id reads back as the English value the baseline stored.
                        let must = f.mustEqual.map { m in f.choices.first { $0.id == m }?.legacyValues.first ?? m }
                        return WCFixtureJob.Field(key: f.key, label: f.label, kind: f.kind.rawValue, help: f.help,
                                                  placeholder: f.placeholder, required: f.required,
                                                  options: f.options, mustEqual: must)
                    },
                    gates: op.gates.map(WCFixtureJob.gate))
            })
    }
}

// MARK: - Explicit definitions, language independence, gates

@Suite("CS1 — explicit job definitions resolve the same in every language")
struct WCJobDefinitionTests {

    @Test("The matrix's 168 jobs are the nine persona packages' jobs, and every launchable job has an explicit definition")
    func coverage() throws {
        let matrix = WCTestSupport.matrixJobIDs
        #expect(matrix.count == 168)
        #expect(Set(matrix).count == 168, "stable job IDs are unique")
        let nine = InvestigatorPersonaPackage.jobs + ResearcherPersonaPackage.jobs + JournalistPersonaPackage.jobs
            + IndividualPersonaPackage.jobs + LawyerPersonaPackage.jobs + SIUPersonaPackage.jobs
            + ForensicAccountantPersonaPackage.jobs + CompliancePersonaPackage.jobs + GenealogistPersonaPackage.jobs
        #expect(Set(nine.map(\.id)) == Set(matrix), "the matrix is exactly the nine active personas' jobs")
        #expect(nine.count == 168)
        for job in PersonaJobCatalogComposer.allJobs {
            let spec = try #require(WCJobDefinitions.spec(forJobID: job.id), "\(job.id) has no explicit definition")
            #expect(spec.personaID == job.persona)
            #expect(spec.revisions.map(\.revision) == Array(1...spec.currentRevision), "\(job.id): revisions are 1…current, none missing")
            let def = try #require(WCCatalog.jobWorkflow(forJob: job), "\(job.id) offers no workflow")
            #expect(def.jobID == job.id && def.revision == spec.currentRevision)
            #expect(spec.revision(1)?.name.english == job.title, "\(job.id): the definition's English name is the job's title")
        }
        #expect(WCCatalog.jobWorkflows.count == PersonaJobCatalogComposer.allJobs.count)
    }

    @Test("Every definition is explicit: unique operation IDs, known types and destinations, choice IDs, gates by operation, completion evidence, a key per string")
    func explicitShape() throws {
        var englishByKey: [String: String] = [:]
        for (jobID, spec) in WCJobDefinitions.byJobID {
            for rev in spec.revisions {
                let ids = rev.operations.map(\.id)
                #expect(Set(ids).count == ids.count, "\(jobID) r\(rev.revision): operation IDs are unique")
                #expect(ids.allSatisfy { $0.hasPrefix(jobID + ".") }, "\(jobID): operation IDs are scoped to the job")
                for op in rev.operations {
                    if let d = op.destination { #expect(Destination(rawValue: d) != nil, "\(op.id): destination \(d)") }
                    for dep in op.dependencies { #expect(ids.contains(dep), "\(op.id) depends on unknown \(dep)") }
                    for f in op.fields {
                        #expect((f.type == .choice) == !f.choices.isEmpty, "\(op.id).\(f.key): choices only on choice fields")
                        #expect(Set(f.choices.map(\.id)).count == f.choices.count)
                        if let m = f.mustEqual {
                            #expect(f.type == .bool ? m == WCChoice.yes : f.choices.contains { $0.id == m }, "\(op.id).\(f.key): mustEqual is a stored value")
                        }
                    }
                }
                #expect(ids.contains(rev.completion.operation), "\(jobID): completion names one of its steps")
                if rev.completion.kind == .document {
                    #expect(rev.operations.first { $0.id == rev.completion.operation }?.posts == rev.completion.docType)
                }
                for t in WCJobDefinitions.translationKeys(rev) {
                    #expect(t.key.hasPrefix("wc."), "\(t.key)")
                    if let prior = englishByKey[t.key] { #expect(prior == t.english, "\(t.key) has two English values") }
                    englishByKey[t.key] = t.english
                }
            }
        }
        #expect(englishByKey.count > 4000)
    }

    @Test("Same operation IDs, field types, choice IDs, gate operands and destinations in all 11 interface variants and a pseudo-locale",
          arguments: WCTestSupport.matrixJobIDs)
    func languageIndependent(jobID: String) throws {
        let spec = try #require(WCJobDefinitions.spec(forJobID: jobID))
        for rev in spec.revisions.map(\.revision) {
            let english = try #require(WCJobDefinitions.resolve(spec, revision: rev, text: .english))
            let expected = WCTestSupport.signature(english)
            let englishText = WCTestSupport.displayStrings(english)
            for (code, source) in WCTestSupport.variants + [("pseudo", WCTestSupport.pseudo)] {
                let other = try #require(WCJobDefinitions.resolve(spec, revision: rev, text: source))
                #expect(WCTestSupport.signature(other) == expected, "\(jobID) r\(rev) differs in \(code)")
                if code != "en" {
                    // Every string the person reads came through its translation key.
                    let shown = WCTestSupport.displayStrings(other)
                    #expect(shown.count == englishText.count)
                    for (a, b) in zip(englishText, shown) { #expect(a != b, "\(jobID) [\(code)] “\(a)” was not routed through a key") }
                }
            }
        }
    }

    @Test("A translated choice still opens its gate; its display text never does; a value recorded before CS1 still counts")
    func translatedChoiceOpensGate() throws {
        var checked = 0
        for (_, spec) in WCJobDefinitions.byJobID {
            for rev in spec.revisions.map(\.revision) {
                let def = try #require(WCJobDefinitions.resolve(spec, revision: rev, text: WCTestSupport.pseudo))
                for op in def.operations {
                    for f in op.fields where f.kind == .choice && f.mustEqual != nil {
                        let want = try #require(f.mustEqual)
                        // The person picks the option whose (translated) label they read; the picker stores its id.
                        let picked = try #require(f.choiceList.first { $0.label == f.displayValue(want) })
                        #expect(picked.label.hasPrefix("⟦"), "the label is translated")
                        #expect(WCFieldValidation.unsatisfiedAssertions([f], values: [f.key: picked.id]).isEmpty)
                        #expect(!WCFieldValidation.unsatisfiedAssertions([f], values: [f.key: picked.label]).isEmpty,
                                "display text is never a stored value")
                        let legacy = try #require(picked.legacyValues.first)
                        #expect(WCFieldValidation.unsatisfiedAssertions([f], values: [f.key: legacy]).isEmpty,
                                "a run recorded before stable IDs keeps its answer")
                        let other = try #require(f.choices.first { $0.id != want })
                        #expect(!WCFieldValidation.unsatisfiedAssertions([f], values: [f.key: other.id]).isEmpty)
                        checked += 1
                    }
                    for gate in op.gates {
                        guard case .fieldEquals(let seq, let key, let value) = gate.rule else { continue }
                        let gated = WCOperation(seq: op.seq, key: op.key, title: op.title, hint: op.hint, postsDocType: nil, gates: [gate])
                        let target = try #require(def.operations.first { $0.seq == seq }?.fields.first { $0.key == key })
                        #expect(WCGatePolicy.lockedReasons(gated, state: .init(confirmed: [], fieldValues: [seq: [key: value]])).isEmpty)
                        let shown = target.kind == .bool ? WCTestSupport.pseudo.yes : target.displayValue(value)
                        #expect(shown != value)
                        #expect(!WCGatePolicy.lockedReasons(gated, state: .init(confirmed: [], fieldValues: [seq: [key: shown]])).isEmpty,
                                "the translated word for the value does not open the gate")
                        checked += 1
                    }
                }
            }
        }
        #expect(checked >= 11, "the ten gated choices and the decision gate were exercised (\(checked))")
    }

    @Test("A choice gate in a definition compares stable IDs whatever language the choice is shown in")
    func choiceGateByID() throws {
        let json = #"""
        {"job": "test.gate", "personaID": "com.kalsmritikosh.persona.test", "documentationID": null, "currentRevision": 1,
         "revisions": [{"revision": 1, "name": ["wc.test.gate.name", "Gate"], "persona": ["wc.persona.test", "Test"],
           "purpose": ["wc.test.gate.purpose", "P"], "completion": {"kind": "decision", "operation": "test.gate.b"},
           "operations": [
             {"id": "test.gate.a", "key": "a", "title": ["k.a.t", "Decide"], "hint": ["k.a.h", "Pick"], "gates": [],
              "fields": [{"key": "outcome", "type": "choice", "label": ["k.a.o.l", "Outcome"], "help": ["k.a.o.h", "H"], "required": true,
                          "choices": [{"id": "approved", "label": ["k.a.o.c.approved", "Approved"], "legacy": ["Approved"]},
                                      {"id": "needs-revision", "label": ["k.a.o.c.needs-revision", "Needs revision"], "legacy": ["Needs revision"]}]}]},
             {"id": "test.gate.b", "key": "b", "title": ["k.b.t", "Produce"], "hint": ["k.b.h", "Go"], "fields": [],
              "gates": [{"rule": "operationConfirmed", "operation": "test.gate.a", "reason": ["wc.gate.previousStep", "Complete the previous step first."]},
                        {"rule": "fieldEquals", "operation": "test.gate.a", "key": "outcome", "value": "approved", "reason": ["k.b.g", "Approve first."]}]}
           ]}]}
        """#
        let spec = try JSONDecoder().decode(WCJobDefinitionSpec.self, from: Data(json.utf8))
        for (code, source) in WCTestSupport.variants + [("pseudo", WCTestSupport.pseudo)] {
            let def = try #require(WCJobDefinitions.resolve(spec, revision: 1, text: source))
            let field = try #require(def.operations[0].fields.first)
            let shownApproved = try #require(field.choiceList.first { $0.id == "approved" }).label
            let produce = def.operations[1]
            // The person picks the option they read as "Approved" in their language; its id is stored.
            let picked = try #require(field.choiceList.first { $0.label == shownApproved })
            let open = WCGatePolicy.RunState(confirmed: [1], fieldValues: [1: ["outcome": picked.id]])
            #expect(WCGatePolicy.lockedReasons(produce, state: open).isEmpty, "[\(code)] the translated choice opens the gate")
            if code != "en" {
                let byText = WCGatePolicy.RunState(confirmed: [1], fieldValues: [1: ["outcome": shownApproved]])
                #expect(!WCGatePolicy.lockedReasons(produce, state: byText).isEmpty, "[\(code)] display text never opens it")
            }
            let legacy = WCGatePolicy.RunState(confirmed: [1], fieldValues: [1: ["outcome": "Approved"]])
            #expect(WCGatePolicy.lockedReasons(produce, state: legacy).isEmpty, "a value recorded before CS1 still opens it")
            let no = WCGatePolicy.RunState(confirmed: [1], fieldValues: [1: ["outcome": "needs-revision"]])
            #expect(!WCGatePolicy.lockedReasons(produce, state: no).isEmpty)
        }
    }

    @Test("Changing a German label or the punctuation of a Japanese step description changes neither routing nor input type")
    func labelAndPunctuationChanges() throws {
        for jobID in WCTestSupport.matrixJobIDs {
            let spec = try #require(WCJobDefinitions.spec(forJobID: jobID))
            let base = try #require(WCJobDefinitions.resolve(spec, revision: spec.currentRevision, text: .english))
            // One German label reworded to words the old factory read as "date range" and "custody";
            // one Japanese step description re-punctuated with semicolons (the old step separator).
            let firstLabel = spec.revision(spec.currentRevision)?.operations.flatMap(\.fields).first?.label.key
            let firstHint = spec.revision(spec.currentRevision)?.operations.first?.hint.key
            let germanLabel = WCTextSource { k, e in k == firstLabel ? "Datum (Zeitraum); Verwahrung: Bereich" : "„\(e)“" }
            let japaneseHint = WCTextSource { k, e in
                k == firstHint ? "まず；次に；最後に；date range；custody；reconcile。" : "【\(e)】" }
            for source in [germanLabel, japaneseHint] {
                let changed = try #require(WCJobDefinitions.resolve(spec, revision: spec.currentRevision, text: source))
                #expect(WCTestSupport.signature(changed) == WCTestSupport.signature(base), "\(jobID)")
                #expect(changed.operations.count == base.operations.count)
                #expect(changed.operations.map(\.launchesSurface) == base.operations.map(\.launchesSurface))
                #expect(changed.operations.flatMap(\.fields).map(\.kind) == base.operations.flatMap(\.fields).map(\.kind))
            }
        }
    }

    @Test("Documentation is found by the job's documentation ID, not its title")
    func documentationByID() throws {
        for job in PersonaJobCatalogComposer.allJobs {
            let spec = try #require(WCJobDefinitions.spec(forJobID: job.id))
            let doc = JobDocumentationCatalog.doc(forJob: job)
            #expect(doc?.jobID == spec.documentationID, "\(job.id)")
            // A different (translated) title changes nothing.
            let renamed = PersonaJob(persona: job.persona, id: job.id, title: "【翻訳】\(job.title)", detail: job.detail, kind: job.kind)
            #expect(JobDocumentationCatalog.doc(forJob: renamed)?.jobID == doc?.jobID)
        }
        #expect(PersonaJobCatalogComposer.allJobs.filter { JobDocumentationCatalog.doc(forJob: $0) != nil }.count == 95)   // the baseline fixture: 95 jobs had a documentation row
    }

    @Test("The step mapping carries confirmations by operation ID across added, skipped and reordered steps, and refuses what is ambiguous")
    func stepMappingPlanner() throws {
        func spec(_ revisions: [(Int, [String])]) throws -> WCJobDefinitionSpec {
            let revs = revisions.map { rev, keys -> String in
                let ops = keys.enumerated().map { i, k -> String in
                    let gate = i == 0 ? "" : #"{"rule": "operationConfirmed", "operation": "t.\#(keys[i - 1])", "reason": ["wc.gate.previousStep", "Complete the previous step first."]}"#
                    return #"{"id": "t.\#(k)", "key": "\#(k)", "title": ["t.\#(k).t", "\#(k.uppercased())"], "hint": ["t.\#(k).h", "h"], "gates": [\#(gate)], "fields": [{"key": "v", "type": "text", "label": ["t.\#(k).v", "V"], "help": ["t.\#(k).vh", "H"], "required": true}]}"#
                }
                return #"{"revision": \#(rev), "name": ["t.n", "T"], "persona": ["t.p", "P"], "purpose": ["t.u", "U"], "completion": {"kind": "decision", "operation": "t.\#(keys.last ?? "")"}, "operations": [\#(ops.joined(separator: ","))]}"#
            }
            let json = #"{"job": "t", "personaID": "p", "documentationID": null, "currentRevision": \#(revisions.last?.0 ?? 1), "revisions": [\#(revs.joined(separator: ","))]}"#
            return try JSONDecoder().decode(WCJobDefinitionSpec.self, from: Data(json.utf8))
        }
        // r1: a b c d → r2: a b x d c (x added after the confirmed work; c and d reordered).
        let s = try spec([(1, ["a", "b", "c", "d"]), (2, ["a", "b", "x", "d", "c"])])
        let r1 = try #require(WCJobDefinitions.resolve(s, revision: 1, text: .english))
        let r2 = try #require(WCJobDefinitions.resolve(s, revision: 2, text: .english))
        let carry = WCStepMapping.plan(from: r1, to: r2, recorded: [1, 2, 3], confirmed: [1, 2], finished: false, text: .english)
        #expect(carry == .carry([1: 1, 2: 2, 3: 5]), "a, b keep their places; c's draft follows c to step 5")
        // The new step x sits at ordinal 3 — where c used to be. It receives nothing.
        let moved = WCStepMapping.remapValues([1: ["v": "A"], 2: ["v": "B"], 3: ["v": "C"]], from: r1, to: r2)
        #expect(moved == [1: ["v": "A"], 2: ["v": "B"], 5: ["v": "C"]])
        #expect(moved[3] == nil, "yesterday's step 3 never lands on today's step 3")
        // A step skipped in the new version, with work recorded on it → ambiguous.
        let s2 = try spec([(1, ["a", "b", "c"]), (2, ["a", "c"])])
        let p2 = WCStepMapping.plan(from: try #require(WCJobDefinitions.resolve(s2, revision: 1, text: .english)),
                                    to: try #require(WCJobDefinitions.resolve(s2, revision: 2, text: .english)),
                                    recorded: [2], confirmed: [1, 2], finished: false, text: .english)
        guard case .ambiguous(let reasons) = p2 else { Issue.record("a removed confirmed step must be ambiguous"); return }
        #expect(reasons.contains { $0.contains("“B”") })
        // The same skip with nothing recorded on the skipped step → carried.
        let p3 = WCStepMapping.plan(from: try #require(WCJobDefinitions.resolve(s2, revision: 1, text: .english)),
                                    to: try #require(WCJobDefinitions.resolve(s2, revision: 2, text: .english)),
                                    recorded: [1], confirmed: [1], finished: false, text: .english)
        #expect(p3 == .carry([1: 1]))
        // A new step placed BEFORE confirmed work → ambiguous (the confirmation would rest on a step nobody did).
        let s4 = try spec([(1, ["a", "b"]), (2, ["n", "a", "b"])])
        let p4 = WCStepMapping.plan(from: try #require(WCJobDefinitions.resolve(s4, revision: 1, text: .english)),
                                    to: try #require(WCJobDefinitions.resolve(s4, revision: 2, text: .english)),
                                    recorded: [1, 2], confirmed: [1, 2], finished: false, text: .english)
        guard case .ambiguous = p4 else { Issue.record("a new step before confirmed work must be ambiguous"); return }
        // A finished run is never moved.
        let p5 = WCStepMapping.plan(from: r1, to: r2, recorded: [1, 2, 3, 4], confirmed: [1, 2, 3, 4], finished: true, text: .english)
        guard case .ambiguous = p5 else { Issue.record("a finished run must stay"); return }
    }
}

// MARK: - The English compatibility fixture

@Suite("CS1 — the explicit definitions reproduce the 1db4bcef English behaviour")
struct WCCompatibilityFixtureTests {

    @Test("Each job's profession label is the profession chooser's own English name, never a code name")
    func professionLabels() throws {
        for job in PersonaJobCatalogComposer.allJobs {
            let spec = try #require(WCJobDefinitions.spec(forJobID: job.id))
            let r1 = try #require(WCJobDefinitions.resolve(spec, revision: 1, text: .english))
            #expect(!["Forensicaccountant", "Siu", "Contentcreator"].contains(r1.persona), "\(job.id): \(r1.persona)")
            #expect(r1.persona.first?.isUppercase == true)
        }
    }

    @Test("Revision 1 of every job equals the captured baseline; only the recorded corrections have a later revision")
    func baselineMatches() throws {
        let baseline = try WCFixtureIO.loadBaseline()
        #expect(baseline.count == PersonaJobCatalogComposer.allJobs.count)
        let corrected = try WCTestSupport.correctedJobIDs()
        #expect(corrected == ["hr.disclosure-review"], "the recorded corrections")
        for base in baseline {
            let spec = try #require(WCJobDefinitions.spec(forJobID: base.jobID))
            let r1 = try #require(WCJobDefinitions.resolve(spec, revision: 1, text: .english))
            let shape = WCTestSupport.fixtureShape(r1, like: base)
            #expect(shape == base, "\(base.jobID): revision 1 differs from the baseline")
            if corrected.contains(base.jobID) {
                #expect(spec.currentRevision == 2)
                #expect(spec.revision(2)?.correction?.isEmpty == false, "\(base.jobID): a correction says why")
            } else {
                #expect(spec.currentRevision == 1, "\(base.jobID) changed without a recorded correction")
            }
        }
    }

    @Test("The app's live text (no translations yet) is the English default, so live workflows match English resolution")
    func liveIsEnglish() throws {
        for def in WCCatalog.jobWorkflows {
            let spec = try #require(def.jobID.flatMap(WCJobDefinitions.spec(forJobID:)))
            let english = try #require(WCJobDefinitions.resolve(spec, revision: def.revision, text: .english))
            #expect(WCTestSupport.displayStrings(def) == WCTestSupport.displayStrings(english), "\(def.defID)")
            #expect(WCTestSupport.signature(def) == WCTestSupport.signature(english))
        }
    }

    @Test("The corrected job (hr.disclosure-review) states the matrix task instead of the generic Ask shell")
    func correctedDisclosureReview() throws {
        let spec = try #require(WCJobDefinitions.spec(forJobID: "hr.disclosure-review"))
        let old = try #require(WCJobDefinitions.resolve(spec, revision: 1, text: .english))
        let new = try #require(WCJobDefinitions.resolve(spec, revision: 2, text: .english))
        #expect(old.operations.map(\.launchesSurface) == ["ask", nil, "handoff"])
        #expect(new.operations.compactMap(\.operationID) == ["hr.disclosure-review.preserve", "hr.disclosure-review.terms",
                                                             "hr.disclosure-review.disclosure", "hr.disclosure-review.refer",
                                                             "hr.disclosure-review.produce"])
        #expect(new.operations.map(\.launchesSurface) == ["audit", "sources", "review", nil, "handoff"])
        #expect(new.completion == WCCompletionEvidence(kind: .document, operation: "hr.disclosure-review.produce", docType: "RPT"))
        let referred = try #require(new.operations[3].fields.first { $0.key == "referred" })
        #expect(referred.kind == .bool && referred.mustEqual == WCChoice.yes)
    }
}

// MARK: - Runs pinned to their revision (repository + v233)

@Suite("CS1 — runs keep their definition revision and step identity", .serialized)
struct WCRunBindingTests {

    private static let job = "job.hr.disclosure-review"

    /// A ledger at v232 holding a run of the disclosure-review job recorded the
    /// way the app recorded it before CS1 (the baseline's three steps; step 1
    /// confirmed; step 2 drafted), plus a posted report and a standalone capture.
    private func legacyLedger() async throws -> (Database, runID: UUID, postedID: UUID) {
        let db = try await MigrationFixtureBuilder.database(atVersion: 232)
        let runID = UUID(), postedID = UUID(), capID = UUID()
        let fields = WorkCenterRepository.encodeFields([
            1: ["notes1": "looked at the posts", WCReservedKey.confirmedAt: "1765000000", WCReservedKey.confirmedBy: "Asha"],
            2: ["decision0": "Yes"]])
        try await db.exec("""
            INSERT INTO work_center_documents (id, doc_number, doc_type, run_id, def_id, step_seq, title, status,
                fields_json, confirmed_seqs, actor, created_at, updated_at)
            VALUES (?, 'WF-2026-0007', 'WF', NULL, ?, NULL, 'Sponsor review', 'released', ?, '1', 'Asha', 1765000000, 1765000000);
            """, [.uuid(runID), .text(Self.job), .text(fields)])
        try await db.exec("""
            INSERT INTO work_center_documents (id, doc_number, doc_type, run_id, def_id, step_seq, title, status,
                fields_json, confirmed_seqs, actor, created_at, updated_at)
            VALUES (?, 'RPT-2026-0003', 'RPT', ?, ?, 1, 'Earlier report', 'confirmed', '{}', '1', 'Asha', 1765000000, 1765000000);
            """, [.uuid(postedID), .uuid(runID), .text(Self.job)])
        try await db.exec("""
            INSERT INTO work_center_documents (id, doc_number, doc_type, run_id, def_id, step_seq, title, status,
                fields_json, confirmed_seqs, actor, created_at, updated_at)
            VALUES (?, 'EXP-2026-0001', 'EXP', NULL, NULL, NULL, 'Export', 'confirmed', '{}', '', 'Asha', 1765000000, 1765000000);
            """, [.uuid(capID)])
        try await db.exec("INSERT INTO work_center_counters (doc_type, year, next_seq) VALUES ('WF', 2026, 8), ('RPT', 2026, 4);", [])
        return (db, runID, postedID)
    }

    @Test("v232 → v233: runs stamped revision 1, captures left alone, binding columns empty, the step map table fixed and registered")
    func migrationV233() async throws {
        let (db, runID, postedID) = try await legacyLedger()
        try await SchemaMigrations.migrate(db)
        #expect(try await db.currentUserVersion() == SchemaMigrations.latestVersion)
        let run = try #require(try await db.query("SELECT def_revision, case_id, case_context_revision, continues_run_id, operation_id FROM work_center_documents WHERE id = ?;", [.uuid(runID)]).first)
        #expect(run.int(0) == 1 && run.string(1) == nil && run.int(2) == nil && run.string(3) == nil && run.string(4) == nil)
        #expect(try await db.query("SELECT def_revision FROM work_center_documents WHERE id = ?;", [.uuid(postedID)]).first?.int(0) == 1)
        #expect(try await db.query("SELECT def_revision FROM work_center_documents WHERE doc_type = 'EXP';", []).first?.int(0) == nil,
                "a capture outside any workflow has no revision")
        #expect(try await db.query("SELECT COUNT(*) FROM work_center_run_steps;", []).first?.int(0) == 0, "mappings are written when a run is used")
        try await db.exec("INSERT INTO work_center_run_steps (run_id, def_revision, seq, operation_id, origin, recorded_at) VALUES (?, 1, 1, 'x.a', 'created', 1);", [.uuid(runID)])
        await #expect(throws: (any Error).self) { try await db.exec("UPDATE work_center_run_steps SET operation_id = 'x.b';", []) }
        await #expect(throws: (any Error).self) { try await db.exec("DELETE FROM work_center_run_steps;", []) }
        await #expect(throws: (any Error).self, "one operation per step per revision") {
            try await db.exec("INSERT INTO work_center_run_steps (run_id, def_revision, seq, operation_id, origin, recorded_at) VALUES (?, 1, 2, 'x.a', 'created', 1);", [.uuid(runID)])
        }
        try await db.exec("INSERT INTO ledger_full_erase (started_at) VALUES (1);", [])
        try await db.exec("DELETE FROM work_center_run_steps;", [])
        try await db.exec("DELETE FROM ledger_full_erase;", [])
        #expect(try await db.query("SELECT COUNT(*) FROM append_only_logs WHERE table_name = 'work_center_run_steps';", []).first?.int(0) == 1)
        #expect(SchemaMigrations.createdTables(inMigration: 233) == ["work_center_run_steps"])
        #expect(CaseDataInventory.entry("work_center_documents")?.lifecycle == .caseID)
        #expect(CaseDataInventory.entry("work_center_run_steps")?.lifecycle == .caseID)
        let unregistered = try await db.withSavepoint("inv") { d in try CaseDataInventory.unregistered(d) }
        #expect(unregistered.isEmpty, "unregistered case tables: \(unregistered)")
        #expect(try await MigrationFaultHarness.integrityOK(db))
    }

    @Test("An old confirmed run opened after the definition changed keeps its revision, its numbered documents and its confirmations on their original operations; the ambiguous mapping offers a new run")
    func oldRunAfterUpdate() async throws {
        let (db, runID, postedID) = try await legacyLedger()
        try await SchemaMigrations.migrate(db)
        let repo = WorkCenterRepository(database: db)

        let binding = try await repo.binding(runID: runID)
        let pinned = try #require(binding.pinned)
        let current = try #require(binding.current)
        #expect(pinned.revision == 1 && current.revision == 2 && binding.isBehind)
        #expect(pinned.operations.compactMap(\.operationID) == ["hr.disclosure-review.s1", "hr.disclosure-review.decide", "hr.disclosure-review.produce"],
                "the old definition reopens in its original order")
        guard case .ambiguous(let reasons) = binding.plan else { Issue.record("step 1 has no counterpart: must be ambiguous"); return }
        #expect(!reasons.isEmpty)
        // Moving the run is refused and changes nothing.
        await #expect(throws: WorkCenterError.self) { _ = try await repo.upgradeRun(runID: runID, actor: "Asha", at: Date()) }
        let unchanged = try #require(try await repo.run(runID))
        #expect(unchanged.defRevision == 1 && unchanged.confirmedSeqs == [1] && unchanged.docNumber == "WF-2026-0007")
        #expect(unchanged.fieldValues[1]?["notes1"] == "looked at the posts")

        // The old run carries on in its original order: step 2 then 3 on revision 1.
        _ = try await repo.confirmStep(runID: runID, seq: 2, actor: "Asha", at: Date(), expectedRevision: 1)
        try await repo.saveFields(runID: runID, seq: 3, values: ["productName": "Sponsor review"], at: Date(), expectedRevision: 1)
        let (posted, finished) = try await repo.confirmStep(runID: runID, seq: 3, actor: "Asha", at: Date())
        let doc = try #require(posted)
        #expect(doc.docType == "RPT" && doc.operationID == "hr.disclosure-review.produce" && doc.defRevision == 1)
        #expect(finished.status == .confirmed && finished.confirmedSeqs == [1, 2, 3])
        #expect(try await repo.stepMap(runID: runID, revision: 1) == [1: "hr.disclosure-review.s1", 2: "hr.disclosure-review.decide", 3: "hr.disclosure-review.produce"],
                "the run's mapping was recorded from the revision it is pinned to")
        let earlier = try #require(try await repo.run(postedID))
        #expect(earlier.docNumber == "RPT-2026-0003", "the earlier numbered document is untouched")

        // A separately recorded new run on the new steps; the old one stays exactly as it is.
        let fresh = try await repo.startReplacementRun(for: runID, actor: "Asha", at: Date())
        #expect(fresh.id != runID && fresh.continuesRunID == runID && fresh.defRevision == 2)
        #expect(fresh.docNumber != finished.docNumber && fresh.docNumber.hasPrefix("WF-"))
        #expect(fresh.confirmedSeqs.isEmpty && fresh.fieldValues.isEmpty, "no old confirmation is applied to the new step at the same ordinal")
        #expect(try await repo.stepMap(runID: fresh.id, revision: 2)[1] == "hr.disclosure-review.preserve")
        let old = try #require(try await repo.run(runID))
        #expect(old.defRevision == 1 && old.confirmedSeqs == [1, 2, 3] && old.status == .confirmed)
        // Step 1 of the new run is a different operation: it is not confirmable without its own entries.
        await #expect(throws: WorkCenterError.self) { _ = try await repo.confirmStep(runID: fresh.id, seq: 1, actor: "Asha", at: Date()) }
    }

    @Test("A recorded mapping that disagrees with the pinned definition is refused — nothing is applied by ordinal")
    func mismatchedMappingRefused() async throws {
        let (db, runID, _) = try await legacyLedger()
        try await SchemaMigrations.migrate(db)
        // The run's recorded step 2 is a different operation than revision 1's step 2.
        try await db.exec("""
            INSERT INTO work_center_run_steps (run_id, def_revision, seq, operation_id, origin, recorded_at) VALUES
              (?, 1, 1, 'hr.disclosure-review.s1', 'created', 1), (?, 1, 2, 'hr.disclosure-review.refer', 'created', 1),
              (?, 1, 3, 'hr.disclosure-review.produce', 'created', 1);
            """, [.uuid(runID), .uuid(runID), .uuid(runID)])
        let repo = WorkCenterRepository(database: db)
        await #expect(throws: WorkCenterError.stepMappingMismatch(seq: 2)) {
            _ = try await repo.confirmStep(runID: runID, seq: 2, actor: "Asha", at: Date())
        }
        #expect(try await repo.run(runID)?.confirmedSeqs == [1])
    }

    @Test("New runs pin the current revision and record their mapping; a stale caller cannot save onto another revision; the case binding is optional")
    func newRunsPinned() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: 0)
        try await SchemaMigrations.migrate(db)
        let repo = WorkCenterRepository(database: db)
        let def = try #require(WCCatalog.definition("job.inv.case-intake"))
        let standalone = try await repo.createRun(defID: def.defID, title: "Standalone", actor: "T", at: Date())
        #expect(standalone.defRevision == def.revision && standalone.caseID == nil && standalone.caseContextRevision == nil)
        #expect(try await repo.stepMap(runID: standalone.id, revision: def.revision) == WCStepMapping.sequenceMap(def))
        let caseID = UUID()
        let bound = try await repo.createRun(defID: def.defID, title: "From a case", actor: "T", at: Date(),
                                             caseID: caseID, caseContextRevision: 3)
        #expect(bound.caseID == caseID && bound.caseContextRevision == 3)
        await #expect(throws: WorkCenterError.runRevisionChanged(expected: def.revision + 1, actual: def.revision)) {
            try await repo.saveFields(runID: standalone.id, seq: 1, values: ["caseNo": "X"], at: Date(), expectedRevision: def.revision + 1)
        }
        // A curated recipe still runs (no operation ids, revision 1).
        let curated = try await repo.createRun(defID: WCCatalog.evidenceIntake.defID, title: "C", actor: "T", at: Date())
        #expect(curated.defRevision == 1)
        let binding = try await repo.binding(runID: curated.id)
        #expect(binding.plan == .same && !binding.isBehind)
    }
}
