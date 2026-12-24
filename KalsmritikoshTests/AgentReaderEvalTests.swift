//
//  AgentReaderEvalTests.swift
//  KalsmritikoshTests
//
//  Agent eval (2026-11-23) — "is it really Investigations Made Easy?" Real solved cases (the public persona packs in
//  Fixtures/InvestigationCases and the hand-keyed supplier case INV-104) worked through the REAL app: a throwaway ledger,
//  the real import, a case over the imported documents, the case permission answered "Allow" for the run, and every
//  question asked through InvestigationAnswerService on the one case path (Brain steps → briefing → parts → reader →
//  merge → second look → verifier). The AI reader is a file exchange: every request the app would send (prefix blocks +
//  suffix) is DUMPED to <root>/<case>/<q>/<kind>-p<part>-r<round>.txt and the reply is read from the same name with
//  `.reply.json` (missing → an honest not_stated placeholder). An agent writes the replies between runs; the next run
//  sends them through the app's merge, second look and verifier. The final shown answer, the rules (AI-off) reading, the
//  briefing, the consent summary, the rules contradictions and the drafted timeline are dumped beside them.
//
//  Debug-only and owner/agent-run only: it runs ONLY when AGENT_EVAL=1 is set or the git-ignored trigger file
//  build/agent-eval.trigger exists (its content, if any, is a comma-separated list of case ids to run). CI never has it.
//  No model, no network, no API spend. Evaluation only — it asserts nothing about answer quality.
//
//  AI-50 (2026-11-24): `AgentReaderHardEvalTests` runs the hard multi-document set (Fixtures/AgentEvalHard + two controls)
//  for a FAIR reader, gated by AGENT_EVAL_HARD=1 or build/agent-eval-hard.trigger. Requests go to
//  requests/<case>/<step>.txt, replies are read from build/agent-eval-hard/requests/<case>/<step>.reply.json; the picture
//  is built before any question, and questions wait until every picture step has a reply. Answer keys are not in the repo.
//
//  AI-50 fair re-run (2026-11-24, "fair2"): BOTH suites now use the `.fair2` layout — requests dumped to
//  requests/<case>/<step>.txt under build/agent-eval-fair2 (console markers AGENTEVAL-FAIR2-DUMP-BEGIN/END), replies read
//  from build/agent-eval-fair2/requests/<case>/<step>.reply.json — and the same flow (AI case picture first, questions only
//  once every picture step has a reply). Each request's first line names it: `CASE=<case> STEP=<step>
//  QUESTION_INDEX=<n | picture | kind>`. Each reply's "answers_question" is compared with the asked question; a mismatch is
//  logged as MISFILED (and still flows through the app, as a real misanswer would). Any question text inside a picture
//  request is logged as LEAK. The hard suite skips its two controls here (the real suite runs them on the same flow).
//
//  AI-50 fair run 3 (2026-11-24, "fair3"): both suites now dump into a FRESH exchange folder, build/agent-eval-fair3
//  (console markers AGENTEVAL-FAIR3-DUMP-BEGIN/END; replies read from build/agent-eval-fair3/requests/<case>/<step>.reply.json),
//  same flow and filing checks as fair2. The real suite also runs six NEW public cases (`AgentEval.real3Cases`,
//  Fixtures/AgentEvalReal3/<case>/, sources in Fixtures/AgentEvalReal3/REAL3_SOURCES.md): 10 real + 6 new + 5 hard = 21.
//  Each question's final.txt gains a NOTES block (conclusion shown / withheld and why, relevance warning, stopped-early
//  reasons) and each case writes run/<case>/ai-runs.txt (the provenance rows of case_ai_runs) and run ids on its records.
//
//  AI-50 fair run 4 (2026-11-25, "fair4"): both suites dump into a FRESH exchange folder, build/agent-eval-fair4 (console
//  markers AGENTEVAL-FAIR4-DUMP-BEGIN/END; replies read from build/agent-eval-fair4/requests/<case>/<step>.reply.json), same
//  flow, filing checks, NOTES and provenance dumps as fair3. The real suite adds six more NEW public cases
//  (`AgentEval.real4Cases`, Fixtures/AgentEvalReal4/<case>/, sources in Fixtures/AgentEvalReal4/REAL4_SOURCES.md):
//  10 real + 6 real3 + 6 real4 + 5 hard = 27.
//
//  AI-50 fair run 5 (2026-11-25, "fair5"; owner: "it should work for any case"): both suites dump into a FRESH exchange
//  folder, build/agent-eval-fair5 (console markers AGENTEVAL-FAIR5-DUMP-BEGIN/END; replies read from
//  build/agent-eval-fair5/requests/<case>/<step>.reply.json), same flow, filing checks, NOTES and provenance dumps as fair4.
//  The real suite adds six NEW international public cases with other currencies, day-first dates and naming
//  (`AgentEval.intl5Cases`, Fixtures/AgentEvalIntl5/<case>/, sources and licence attributions in
//  Fixtures/AgentEvalIntl5/INTL5_SOURCES.md): 10 real + 6 real3 + 6 real4 + 6 intl5 + 5 hard = 33.
//
//  AI-50 fair run 6 (2026-11-25, "fair6"; owner: "it should work for any case"): both suites dump into a FRESH exchange
//  folder, build/agent-eval-fair6 (console markers AGENTEVAL-FAIR6-DUMP-BEGIN/END; replies read from
//  build/agent-eval-fair6/requests/<case>/<step>.reply.json), same flow, filing checks, NOTES and provenance dumps as fair5.
//  The real suite adds six NEW public cases from domains and countries not yet covered — health-care fraud (DOJ), insurance
//  fraud (UK CPS), business email compromise (DOJ), procurement bid-rigging in Canada (Competition Bureau), a New Zealand
//  SFO case, and a pounds-and-dollars bribery case (UK SFO) — (`AgentEval.mix6Cases`, Fixtures/AgentEvalMix6/<case>/,
//  sources and licence attributions in Fixtures/AgentEvalMix6/MIX6_SOURCES.md):
//  10 real + 6 real3 + 6 real4 + 6 intl5 + 6 mix6 + 5 hard = 39.
//
//  AI-50 fair run 7 (2026-11-26, "fair7"): both suites dump into a FRESH exchange folder, build/agent-eval-fair7 (console
//  markers AGENTEVAL-FAIR7-DUMP-BEGIN/END; replies read from build/agent-eval-fair7/requests/<case>/<step>.reply.json), same
//  flow, filing checks, NOTES and provenance dumps as fair6. The real suite adds six NEW US public cases from fields not yet
//  covered — cryptocurrency fraud (SDNY), tax-return-preparer fraud (DOJ Tax Division), romance fraud (SD Ill.), vessel
//  pollution (DOJ ENRD), soccer bribery (EDNY) and procurement bid-rigging (DOJ Antitrust) — (`AgentEval.us7Cases`,
//  Fixtures/AgentEvalUS7/<case>/, sources in Fixtures/AgentEvalUS7/US7_SOURCES.md):
//  10 real + 6 real3 + 6 real4 + 6 intl5 + 6 mix6 + 6 us7 + 5 hard = 45.
//
//  AI-50 fair run 8 (2026-11-27, "fair8"): both suites dump into a FRESH exchange folder, build/agent-eval-fair8 (console
//  markers AGENTEVAL-FAIR8-DUMP-BEGIN/END; replies read from build/agent-eval-fair8/requests/<case>/<step>.reply.json), same
//  flow, filing checks, NOTES and provenance dumps as fair7 — the first fresh blind round after Accuracy E1–E6 (FAIR7 §6).
//  The real suite adds six NEW US public cases from fields not yet covered — wildlife trafficking (SDNY), ransomware (DOJ
//  Criminal Division), art fraud (SDNY), campaign finance (SDNY), PPP loan fraud (ND Okla.) and food safety (DOJ Civil
//  Division) — (`AgentEval.new8Cases`, Fixtures/AgentEvalNew8/<case>/, sources in Fixtures/AgentEvalNew8/NEW8_SOURCES.md):
//  10 real + 6 real3 + 6 real4 + 6 intl5 + 6 mix6 + 6 us7 + 6 new8 + 5 hard = 51.
//  AI-50 fair run 9 (2026-11-28, "fair9"): the first blind round after E7–E10, a FRESH exchange folder build/agent-eval-fair9
//  (console markers AGENTEVAL-FAIR9-DUMP-BEGIN/END; replies read from build/agent-eval-fair9/requests/<case>/<step>.reply.json),
//  same flow, plus 6 NEW US public cases from fields never used before (insider trading, export control, visa fraud,
//  counterfeit goods, elder fraud, opioid diversion) — (`AgentEval.new9Cases`, Fixtures/AgentEvalNew9/<case>/, sources in
//  Fixtures/AgentEvalNew9/NEW9_SOURCES.md): 10 real + 6 real3 + 6 real4 + 6 intl5 + 6 mix6 + 6 us7 + 6 new8 + 6 new9 + 5 hard = 57.
//  AI-50 fair run 10 (2026-11-29, "fair10"): the first blind round after E11–E19 (the question task's name-variant,
//  anonymised-party and dated-conflict rules, the second look's "Correction:" claims, the classifier's wording kind), a
//  FRESH exchange folder build/agent-eval-fair10 (markers AGENTEVAL-FAIR10-DUMP-BEGIN/END); the same 57 cases as fair9.
//

#if DEBUG
import Foundation
import Testing
@testable import Kalsmritikosh

enum AgentEval {
    static let repoRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    static var trigger: URL { repoRoot.appendingPathComponent("build/agent-eval.trigger") }

    static var isOn: Bool {
        ProcessInfo.processInfo.environment["AGENT_EVAL"] == "1" || FileManager.default.fileExists(atPath: trigger.path)
    }

    /// The case ids to run (trigger content or AGENT_EVAL_CASES); empty = all.
    static var selected: Set<String> {
        let raw = ProcessInfo.processInfo.environment["AGENT_EVAL_CASES"]
            ?? ((try? String(contentsOf: trigger, encoding: .utf8)) ?? "")
        return Set(raw.split(whereSeparator: { $0 == "," || $0.isNewline || $0 == " " }).map(String.init).filter { !$0.isEmpty })
    }

    /// The exchange folder: the first of these the test host can write and read back.
    static let root: URL = {
        var candidates: [URL] = []
        if let d = ProcessInfo.processInfo.environment["AGENT_EVAL_DIR"] { candidates.append(URL(fileURLWithPath: d, isDirectory: true)) }
        candidates.append(URL(fileURLWithPath: "/tmp/agent-eval", isDirectory: true))
        candidates.append(repoRoot.appendingPathComponent("build/agent-eval", isDirectory: true))
        candidates.append(FileManager.default.temporaryDirectory.appendingPathComponent("agent-eval", isDirectory: true))
        for c in candidates {
            do {
                try FileManager.default.createDirectory(at: c, withIntermediateDirectories: true)
                let probe = c.appendingPathComponent(".probe")
                try Data("ok".utf8).write(to: probe)
                if (try? String(contentsOf: probe, encoding: .utf8)) == "ok" {
                    print("AGENTEVAL|root|\(c.path)")
                    return c
                }
            } catch {
                print("AGENTEVAL|root-rejected|\(c.path)|\(error.localizedDescription)")
            }
        }
        return candidates.last!
    }()

    /// Where the agent's replies are read from: the git-ignored build/agent-eval in the repo (the sandboxed test host may
    /// read the repo but write only its container, which the shell cannot read), else the exchange folder.
    static let replies = repoRoot.appendingPathComponent("build/agent-eval", isDirectory: true)

    // MARK: - AI-50 (2026-11-24): the hard multi-document set, laid out for a FAIR reader

    /// The hard set runs only when AGENT_EVAL_HARD=1 is set or the git-ignored trigger build/agent-eval-hard.trigger exists
    /// (its content, if any, is a comma-separated list of case ids to run).
    static var hardTrigger: URL { repoRoot.appendingPathComponent("build/agent-eval-hard.trigger") }
    static var hardOn: Bool {
        ProcessInfo.processInfo.environment["AGENT_EVAL_HARD"] == "1" || FileManager.default.fileExists(atPath: hardTrigger.path)
    }
    static var hardSelected: Set<String> {
        let raw = ProcessInfo.processInfo.environment["AGENT_EVAL_CASES"]
            ?? ((try? String(contentsOf: hardTrigger, encoding: .utf8)) ?? "")
        return Set(raw.split(whereSeparator: { $0 == "," || $0.isNewline || $0 == " " }).map(String.init).filter { !$0.isEmpty })
    }
    /// Debug escape hatch: dump the question requests even while picture steps still lack replies (unfair; off by default).
    static var forceQuestions: Bool { ProcessInfo.processInfo.environment["AGENT_EVAL_FORCE_QUESTIONS"] == "1" }
    /// Owner decision 2026-11-30 — the second AI check's level for this run: AGENT_EVAL_PRECISION=full measures the Highest
    /// Precision plan (every answer checked); anything else the standard plans (risky answers only).
    static var precisionLevel: PrecisionChecks.Level {
        ProcessInfo.processInfo.environment["AGENT_EVAL_PRECISION"] == "full" ? .full : .standard
    }
    /// Owner decision 2026-12-05 — the second look's policy for this run: AGENT_EVAL_LOOK=none|risky|always (default always,
    /// as in every fair run before; set it to measure a plan: none = AI Included, risky = AI Pro).
    static var lookPolicy: SecondLookPolicy {
        SecondLookPolicy(rawValue: ProcessInfo.processInfo.environment["AGENT_EVAL_LOOK"] ?? "") ?? .always
    }
    /// The second AI check as the person sees it under the answer (its line, and the decided answer when there is one).
    static func describeCheck(_ c: AnswerCheck.Status) -> String {
        var out = "--- SECOND AI CHECK (level \(c.level.rawValue); \(c.reason)) ---\n\(c.line)\n"
        if case .finished(_, _, let decided?) = c.step { out += "--- DECIDED ANSWER ---\n\(decided)\n" }
        return out
    }

    /// The hard set's exchange folder: requests/<case>/<step>.txt (what the reader may open) and run/<case>/… (everything
    /// else: the questions' rules readings, final answers, briefings — the reader never opens these).
    static let hardRoot: URL = {
        var candidates: [URL] = []
        if let d = ProcessInfo.processInfo.environment["AGENT_EVAL_HARD_DIR"] { candidates.append(URL(fileURLWithPath: d, isDirectory: true)) }
        candidates.append(repoRoot.appendingPathComponent("build/agent-eval-hard", isDirectory: true))
        candidates.append(URL(fileURLWithPath: "/tmp/agent-eval-hard", isDirectory: true))
        candidates.append(FileManager.default.temporaryDirectory.appendingPathComponent("agent-eval-hard", isDirectory: true))
        for c in candidates {
            do {
                try FileManager.default.createDirectory(at: c, withIntermediateDirectories: true)
                let probe = c.appendingPathComponent(".probe")
                try Data("ok".utf8).write(to: probe)
                if (try? String(contentsOf: probe, encoding: .utf8)) == "ok" {
                    print("AGENTEVAL|hard-root|\(c.path)")
                    return c
                }
            } catch {
                print("AGENTEVAL|hard-root-rejected|\(c.path)|\(error.localizedDescription)")
            }
        }
        return candidates.last!
    }()
    /// The reader's replies for the hard set: build/agent-eval-hard/requests/<case>/<step>.reply.json in the repo.
    static let hardReplies = repoRoot.appendingPathComponent("build/agent-eval-hard", isDirectory: true)

    /// AI-50 fair re-run ("fair2"): one fresh exchange folder for BOTH suites. The sandboxed test host usually cannot write
    /// the repo, so it falls back to its container and every dump is also printed to the console for extract.py.
    static let fair2Root: URL = {
        var candidates: [URL] = []
        if let d = ProcessInfo.processInfo.environment["AGENT_EVAL_FAIR2_DIR"] { candidates.append(URL(fileURLWithPath: d, isDirectory: true)) }
        candidates.append(repoRoot.appendingPathComponent("build/agent-eval-fair2", isDirectory: true))
        candidates.append(URL(fileURLWithPath: "/tmp/agent-eval-fair2", isDirectory: true))
        candidates.append(FileManager.default.temporaryDirectory.appendingPathComponent("agent-eval-fair2", isDirectory: true))
        for c in candidates {
            do {
                try FileManager.default.createDirectory(at: c, withIntermediateDirectories: true)
                let probe = c.appendingPathComponent(".probe")
                try Data("ok".utf8).write(to: probe)
                if (try? String(contentsOf: probe, encoding: .utf8)) == "ok" {
                    print("AGENTEVAL|fair2-root|\(c.path)")
                    return c
                }
            } catch {
                print("AGENTEVAL|fair2-root-rejected|\(c.path)|\(error.localizedDescription)")
            }
        }
        return candidates.last!
    }()
    /// fair2: the two suites share the process-wide case permission answer (`CaseReadConsent.shared.scriptedAnswer`), so
    /// when both are run together the second waits for the first.
    actor RunLock {
        private var busy = false
        private var waiters: [CheckedContinuation<Void, Never>] = []
        func acquire() async {
            if !busy { busy = true; return }
            await withCheckedContinuation { waiters.append($0) }
        }
        func release() {
            if waiters.isEmpty { busy = false } else { waiters.removeFirst().resume() }
        }
    }
    static let runLock = RunLock()
    static func serially<T: Sendable>(_ body: () async throws -> T) async throws -> T {
        await runLock.acquire()
        do { let r = try await body(); await runLock.release(); return r } catch { await runLock.release(); throw error }
    }

    /// The reader's replies for the fair re-run: build/agent-eval-fair2/requests/<case>/<step>.reply.json in the repo.
    static let fair2Replies = repoRoot.appendingPathComponent("build/agent-eval-fair2", isDirectory: true)

    /// AI-50 fair run 3 ("fair3"): a fresh exchange folder for both suites (fair2's replies are never reused).
    static let fair3Root: URL = {
        var candidates: [URL] = []
        if let d = ProcessInfo.processInfo.environment["AGENT_EVAL_FAIR3_DIR"] { candidates.append(URL(fileURLWithPath: d, isDirectory: true)) }
        candidates.append(repoRoot.appendingPathComponent("build/agent-eval-fair3", isDirectory: true))
        candidates.append(URL(fileURLWithPath: "/tmp/agent-eval-fair3", isDirectory: true))
        candidates.append(FileManager.default.temporaryDirectory.appendingPathComponent("agent-eval-fair3", isDirectory: true))
        for c in candidates {
            do {
                try FileManager.default.createDirectory(at: c, withIntermediateDirectories: true)
                let probe = c.appendingPathComponent(".probe")
                try Data("ok".utf8).write(to: probe)
                if (try? String(contentsOf: probe, encoding: .utf8)) == "ok" {
                    print("AGENTEVAL|fair3-root|\(c.path)")
                    return c
                }
            } catch {
                print("AGENTEVAL|fair3-root-rejected|\(c.path)|\(error.localizedDescription)")
            }
        }
        return candidates.last!
    }()
    /// The reader's replies for fair run 3: build/agent-eval-fair3/requests/<case>/<step>.reply.json in the repo.
    static let fair3Replies = repoRoot.appendingPathComponent("build/agent-eval-fair3", isDirectory: true)

    /// AI-50 fair run 4 ("fair4"): a fresh exchange folder for both suites (no earlier run's replies are reused).
    static let fair4Root: URL = {
        var candidates: [URL] = []
        if let d = ProcessInfo.processInfo.environment["AGENT_EVAL_FAIR4_DIR"] { candidates.append(URL(fileURLWithPath: d, isDirectory: true)) }
        candidates.append(repoRoot.appendingPathComponent("build/agent-eval-fair4", isDirectory: true))
        candidates.append(URL(fileURLWithPath: "/tmp/agent-eval-fair4", isDirectory: true))
        candidates.append(FileManager.default.temporaryDirectory.appendingPathComponent("agent-eval-fair4", isDirectory: true))
        for c in candidates {
            do {
                try FileManager.default.createDirectory(at: c, withIntermediateDirectories: true)
                let probe = c.appendingPathComponent(".probe")
                try Data("ok".utf8).write(to: probe)
                if (try? String(contentsOf: probe, encoding: .utf8)) == "ok" {
                    print("AGENTEVAL|fair4-root|\(c.path)")
                    return c
                }
            } catch {
                print("AGENTEVAL|fair4-root-rejected|\(c.path)|\(error.localizedDescription)")
            }
        }
        return candidates.last!
    }()
    /// The reader's replies for fair run 4: build/agent-eval-fair4/requests/<case>/<step>.reply.json in the repo.
    static let fair4Replies = repoRoot.appendingPathComponent("build/agent-eval-fair4", isDirectory: true)

    /// AI-50 fair run 5 ("fair5"): a fresh exchange folder for both suites (no earlier run's replies are reused).
    static let fair5Root: URL = {
        var candidates: [URL] = []
        if let d = ProcessInfo.processInfo.environment["AGENT_EVAL_FAIR5_DIR"] { candidates.append(URL(fileURLWithPath: d, isDirectory: true)) }
        candidates.append(repoRoot.appendingPathComponent("build/agent-eval-fair5", isDirectory: true))
        candidates.append(URL(fileURLWithPath: "/tmp/agent-eval-fair5", isDirectory: true))
        candidates.append(FileManager.default.temporaryDirectory.appendingPathComponent("agent-eval-fair5", isDirectory: true))
        for c in candidates {
            do {
                try FileManager.default.createDirectory(at: c, withIntermediateDirectories: true)
                let probe = c.appendingPathComponent(".probe")
                try Data("ok".utf8).write(to: probe)
                if (try? String(contentsOf: probe, encoding: .utf8)) == "ok" {
                    print("AGENTEVAL|fair5-root|\(c.path)")
                    return c
                }
            } catch {
                print("AGENTEVAL|fair5-root-rejected|\(c.path)|\(error.localizedDescription)")
            }
        }
        return candidates.last!
    }()
    /// The reader's replies for fair run 5: build/agent-eval-fair5/requests/<case>/<step>.reply.json in the repo.
    static let fair5Replies = repoRoot.appendingPathComponent("build/agent-eval-fair5", isDirectory: true)

    /// AI-50 fair run 6 ("fair6"): a fresh exchange folder for both suites (no earlier run's replies are reused).
    static let fair6Root: URL = {
        var candidates: [URL] = []
        if let d = ProcessInfo.processInfo.environment["AGENT_EVAL_FAIR6_DIR"] { candidates.append(URL(fileURLWithPath: d, isDirectory: true)) }
        candidates.append(repoRoot.appendingPathComponent("build/agent-eval-fair6", isDirectory: true))
        candidates.append(URL(fileURLWithPath: "/tmp/agent-eval-fair6", isDirectory: true))
        candidates.append(FileManager.default.temporaryDirectory.appendingPathComponent("agent-eval-fair6", isDirectory: true))
        for c in candidates {
            do {
                try FileManager.default.createDirectory(at: c, withIntermediateDirectories: true)
                let probe = c.appendingPathComponent(".probe")
                try Data("ok".utf8).write(to: probe)
                if (try? String(contentsOf: probe, encoding: .utf8)) == "ok" {
                    print("AGENTEVAL|fair6-root|\(c.path)")
                    return c
                }
            } catch {
                print("AGENTEVAL|fair6-root-rejected|\(c.path)|\(error.localizedDescription)")
            }
        }
        return candidates.last!
    }()
    /// The reader's replies for fair run 6: build/agent-eval-fair6/requests/<case>/<step>.reply.json in the repo.
    static let fair6Replies = repoRoot.appendingPathComponent("build/agent-eval-fair6", isDirectory: true)

    /// AI-50 fair run 7 ("fair7"): a fresh exchange folder for both suites (no earlier run's replies are reused).
    static let fair7Root: URL = {
        var candidates: [URL] = []
        if let d = ProcessInfo.processInfo.environment["AGENT_EVAL_FAIR7_DIR"] { candidates.append(URL(fileURLWithPath: d, isDirectory: true)) }
        candidates.append(repoRoot.appendingPathComponent("build/agent-eval-fair7", isDirectory: true))
        candidates.append(URL(fileURLWithPath: "/tmp/agent-eval-fair7", isDirectory: true))
        candidates.append(FileManager.default.temporaryDirectory.appendingPathComponent("agent-eval-fair7", isDirectory: true))
        for c in candidates {
            do {
                try FileManager.default.createDirectory(at: c, withIntermediateDirectories: true)
                let probe = c.appendingPathComponent(".probe")
                try Data("ok".utf8).write(to: probe)
                if (try? String(contentsOf: probe, encoding: .utf8)) == "ok" {
                    print("AGENTEVAL|fair7-root|\(c.path)")
                    return c
                }
            } catch {
                print("AGENTEVAL|fair7-root-rejected|\(c.path)|\(error.localizedDescription)")
            }
        }
        return candidates.last!
    }()
    /// The reader's replies for fair run 7: build/agent-eval-fair7/requests/<case>/<step>.reply.json in the repo.
    static let fair7Replies = repoRoot.appendingPathComponent("build/agent-eval-fair7", isDirectory: true)

    /// AI-50 fair run 8 ("fair8"): a fresh exchange folder for both suites (no earlier run's replies are reused).
    static let fair8Root: URL = {
        var candidates: [URL] = []
        if let d = ProcessInfo.processInfo.environment["AGENT_EVAL_FAIR8_DIR"] { candidates.append(URL(fileURLWithPath: d, isDirectory: true)) }
        candidates.append(repoRoot.appendingPathComponent("build/agent-eval-fair8", isDirectory: true))
        candidates.append(URL(fileURLWithPath: "/tmp/agent-eval-fair8", isDirectory: true))
        candidates.append(FileManager.default.temporaryDirectory.appendingPathComponent("agent-eval-fair8", isDirectory: true))
        for c in candidates {
            do {
                try FileManager.default.createDirectory(at: c, withIntermediateDirectories: true)
                let probe = c.appendingPathComponent(".probe")
                try Data("ok".utf8).write(to: probe)
                if (try? String(contentsOf: probe, encoding: .utf8)) == "ok" {
                    print("AGENTEVAL|fair8-root|\(c.path)")
                    return c
                }
            } catch {
                print("AGENTEVAL|fair8-root-rejected|\(c.path)|\(error.localizedDescription)")
            }
        }
        return candidates.last!
    }()
    /// The reader's replies for fair run 8: build/agent-eval-fair8/requests/<case>/<step>.reply.json in the repo.
    static let fair8Replies = repoRoot.appendingPathComponent("build/agent-eval-fair8", isDirectory: true)

    /// AI-50 fair run 9 ("fair9", 2026-11-28): a fresh exchange folder for both suites — the first blind round after E7–E10.
    static let fair9Root: URL = {
        var candidates: [URL] = []
        if let d = ProcessInfo.processInfo.environment["AGENT_EVAL_FAIR9_DIR"] { candidates.append(URL(fileURLWithPath: d, isDirectory: true)) }
        candidates.append(repoRoot.appendingPathComponent("build/agent-eval-fair9", isDirectory: true))
        candidates.append(URL(fileURLWithPath: "/tmp/agent-eval-fair9", isDirectory: true))
        candidates.append(FileManager.default.temporaryDirectory.appendingPathComponent("agent-eval-fair9", isDirectory: true))
        for c in candidates {
            do {
                try FileManager.default.createDirectory(at: c, withIntermediateDirectories: true)
                let probe = c.appendingPathComponent(".probe")
                try Data("ok".utf8).write(to: probe)
                if (try? String(contentsOf: probe, encoding: .utf8)) == "ok" {
                    print("AGENTEVAL|fair9-root|\(c.path)")
                    return c
                }
            } catch {
                print("AGENTEVAL|fair9-root-rejected|\(c.path)|\(error.localizedDescription)")
            }
        }
        return candidates.last!
    }()
    /// The reader's replies for fair run 9: build/agent-eval-fair9/requests/<case>/<step>.reply.json in the repo.
    static let fair9Replies = repoRoot.appendingPathComponent("build/agent-eval-fair9", isDirectory: true)

    /// AI-50 fair run 10 ("fair10", 2026-11-29): a fresh exchange folder for both suites — the first blind round after E11–E19
    /// (the question task's name-variant, anonymised-party and dated-conflict rules, the second look's corrections, the
    /// classifier's wording kind). Same 57 cases as fair9.
    static let fair10Root: URL = {
        var candidates: [URL] = []
        if let d = ProcessInfo.processInfo.environment["AGENT_EVAL_FAIR10_DIR"] { candidates.append(URL(fileURLWithPath: d, isDirectory: true)) }
        candidates.append(repoRoot.appendingPathComponent("build/agent-eval-fair10", isDirectory: true))
        candidates.append(URL(fileURLWithPath: "/tmp/agent-eval-fair10", isDirectory: true))
        candidates.append(FileManager.default.temporaryDirectory.appendingPathComponent("agent-eval-fair10", isDirectory: true))
        for c in candidates {
            do {
                try FileManager.default.createDirectory(at: c, withIntermediateDirectories: true)
                let probe = c.appendingPathComponent(".probe")
                try Data("ok".utf8).write(to: probe)
                if (try? String(contentsOf: probe, encoding: .utf8)) == "ok" {
                    print("AGENTEVAL|fair10-root|\(c.path)")
                    return c
                }
            } catch {
                print("AGENTEVAL|fair10-root-rejected|\(c.path)|\(error.localizedDescription)")
            }
        }
        return candidates.last!
    }()
    /// The reader's replies for fair run 10: build/agent-eval-fair10/requests/<case>/<step>.reply.json in the repo.
    static let fair10Replies = repoRoot.appendingPathComponent("build/agent-eval-fair10", isDirectory: true)
    /// AI-50 fair run 11 ("fair11", 2026-11-30): a fresh exchange folder — the first blind round after E20–E22, the second AI
    /// check (case.second / case.decide) and the AI page reading. Same 57 cases as fair10.
    static let fair11Root: URL = {
        var candidates: [URL] = []
        if let d = ProcessInfo.processInfo.environment["AGENT_EVAL_FAIR11_DIR"] { candidates.append(URL(fileURLWithPath: d, isDirectory: true)) }
        candidates.append(repoRoot.appendingPathComponent("build/agent-eval-fair11", isDirectory: true))
        candidates.append(URL(fileURLWithPath: "/tmp/agent-eval-fair11", isDirectory: true))
        candidates.append(FileManager.default.temporaryDirectory.appendingPathComponent("agent-eval-fair11", isDirectory: true))
        for c in candidates {
            do {
                try FileManager.default.createDirectory(at: c, withIntermediateDirectories: true)
                let probe = c.appendingPathComponent(".probe")
                try Data("ok".utf8).write(to: probe)
                if (try? String(contentsOf: probe, encoding: .utf8)) == "ok" {
                    print("AGENTEVAL|fair11-root|\(c.path)")
                    return c
                }
            } catch {
                print("AGENTEVAL|fair11-root-rejected|\(c.path)|\(error.localizedDescription)")
            }
        }
        return candidates.last!
    }()
    /// The reader's replies for fair run 11: build/agent-eval-fair11/requests/<case>/<step>.reply.json in the repo.
    static let fair11Replies = repoRoot.appendingPathComponent("build/agent-eval-fair11", isDirectory: true)

    /// Where each dump goes and where each reply is read from.
    enum Layout: Sendable, Equatable {
        /// The 2026-11-23 layout: <case>/<q>/<kind>-p<part>-r<round>.txt, <case>/_<kind>/… for case-level reads.
        case classic
        /// AI-50: requests/<case>/<step>.txt with <step> = [<q>-]<kind>-p<part>-r<round>; every other dump under run/<case>/.
        case hard
        /// AI-50 fair re-run: the `.hard` file layout in build/agent-eval-fair2, used by both suites.
        case fair2
        /// AI-50 fair run 3: the `.fair2` layout and checks in a fresh build/agent-eval-fair3.
        case fair3
        /// AI-50 fair run 4: the `.fair3` layout, checks and extra dumps in a fresh build/agent-eval-fair4.
        case fair4
        /// AI-50 fair run 5: the `.fair4` layout, checks and extra dumps in a fresh build/agent-eval-fair5.
        case fair5
        /// AI-50 fair run 6: the `.fair5` layout, checks and extra dumps in a fresh build/agent-eval-fair6.
        case fair6
        /// AI-50 fair run 7: the `.fair6` layout, checks and extra dumps in a fresh build/agent-eval-fair7.
        case fair7
        /// AI-50 fair run 8: the `.fair7` layout, checks and extra dumps in a fresh build/agent-eval-fair8.
        case fair8
        /// AI-50 fair run 9: the `.fair8` layout, checks and extra dumps in a fresh build/agent-eval-fair9.
        case fair9
        /// AI-50 fair run 10: the `.fair9` layout, checks and extra dumps in a fresh build/agent-eval-fair10.
        case fair10
        /// AI-50 fair run 11: the same in a fresh build/agent-eval-fair11 (with the second AI check and page reading).
        case fair11

        /// The fair layouts: self-identifying first line, MISFILED / LEAK checks, filing-checks.txt.
        var isFair: Bool { self == .fair2 || self == .fair3 || self == .fair4 || self == .fair5 || self == .fair6 || self == .fair7 || self == .fair8 || self == .fair9 || self == .fair10 || self == .fair11 }
        /// fair3 and later: NOTES per question, ai-runs.txt and run ids on the picture records.
        var hasRunNotes: Bool { self == .fair3 || self == .fair4 || self == .fair5 || self == .fair6 || self == .fair7 || self == .fair8 || self == .fair9 || self == .fair10 || self == .fair11 }

        var root: URL {
            switch self { case .classic: AgentEval.root; case .hard: AgentEval.hardRoot; case .fair2: AgentEval.fair2Root; case .fair3: AgentEval.fair3Root; case .fair4: AgentEval.fair4Root; case .fair5: AgentEval.fair5Root; case .fair6: AgentEval.fair6Root; case .fair7: AgentEval.fair7Root; case .fair8: AgentEval.fair8Root; case .fair9: AgentEval.fair9Root; case .fair10: AgentEval.fair10Root; case .fair11: AgentEval.fair11Root }
        }
        var replies: URL {
            switch self { case .classic: AgentEval.replies; case .hard: AgentEval.hardReplies; case .fair2: AgentEval.fair2Replies; case .fair3: AgentEval.fair3Replies; case .fair4: AgentEval.fair4Replies; case .fair5: AgentEval.fair5Replies; case .fair6: AgentEval.fair6Replies; case .fair7: AgentEval.fair7Replies; case .fair8: AgentEval.fair8Replies; case .fair9: AgentEval.fair9Replies; case .fair10: AgentEval.fair10Replies; case .fair11: AgentEval.fair11Replies }
        }
        /// The console marker prefix extract.py looks for.
        var tag: String {
            switch self { case .classic: "AGENTEVAL"; case .hard: "AGENTEVAL-HARD"; case .fair2: "AGENTEVAL-FAIR2"; case .fair3: "AGENTEVAL-FAIR3"; case .fair4: "AGENTEVAL-FAIR4"; case .fair5: "AGENTEVAL-FAIR5"; case .fair6: "AGENTEVAL-FAIR6"; case .fair7: "AGENTEVAL-FAIR7"; case .fair8: "AGENTEVAL-FAIR8"; case .fair9: "AGENTEVAL-FAIR9"; case .fair10: "AGENTEVAL-FAIR10"; case .fair11: "AGENTEVAL-FAIR11" }
        }

        /// One AI request's path without extension; `question` nil for case-level reads (picture, suggestions …).
        func request(_ caseID: String, question: String?, kind: String, part: Int, round: Int) -> String {
            switch self {
            case .classic: return "\(caseID)/\(question ?? "_\(kind)")/\(kind)-p\(part)-r\(round)"
            case .hard, .fair2, .fair3, .fair4, .fair5, .fair6, .fair7, .fair8, .fair9, .fair10, .fair11: return "requests/\(caseID)/\(question.map { "\($0)-" } ?? "")\(kind)-p\(part)-r\(round)"
            }
        }

        /// Any other dump of a case (never a request).
        func output(_ caseID: String, _ name: String) -> String { self == .classic ? "\(caseID)/\(name)" : "run/\(caseID)/\(name)" }
    }

    /// Every dump is written to the exchange folder AND printed to the console between markers
    /// (scripts outside the host extract it from the test console log).
    static func write(_ text: String, _ path: String, _ layout: Layout = .classic) {
        let url = layout.root.appendingPathComponent(path)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: url)
        } catch {
            print("AGENTEVAL|write-failed|\(path)|\(error.localizedDescription)")
        }
        let tag = layout.tag
        print("\(tag)-DUMP-BEGIN \(path)\n\(text)\n\(tag)-DUMP-END \(path)")
    }

    static func read(_ path: String, _ layout: Layout = .classic) -> String? {
        if let s = try? String(contentsOf: layout.replies.appendingPathComponent(path), encoding: .utf8) { return s }
        return try? String(contentsOf: layout.root.appendingPathComponent(path), encoding: .utf8)
    }

    static let placeholder = #"{"status": "not_stated", "claims": [], "answer": ""}"#

    struct Question { let id: String; let text: String }
    struct Case {
        let id: String
        let title: String
        /// (file name, bytes) in import order.
        let files: () throws -> [(String, Data)]
        let questions: [Question]
    }

    static func pack(_ names: [String]) -> () throws -> [(String, Data)] {
        { try names.map { ($0, try Data(contentsOf: try InvestigationCasePacks.url($0))) } }
    }

    static let inv104Source = repoRoot.appendingPathComponent("Kalsmritikosh/Resources/Fixtures/\(SupplierINV104Fixture.folderName)", isDirectory: true)

    /// The cases and the questions (investigator wording; the answer keys stay out of the test).
    static let cases: [Case] = [
        Case(id: "forensic", title: "West Point embezzlement — funds tracing", files: pack(["forensic-press-release.txt"]), questions: [
            .init(id: "q1", text: "How much did Bobbie Cyana Ryan authorize in payments to CWG Enterprises?"),
            .init(id: "q2", text: "How did the government's money reach Ryan's own account?"),
            .init(id: "q3", text: "What bond was Ryan released on, and when is her next court appearance?"),
        ]),
        Case(id: "investigator", title: "Goodyear trade secrets", files: pack(["investigator-press-release.txt"]), questions: [
            .init(id: "q1", text: "Who was charged with stealing trade secrets from Goodyear, and what company did they work for?"),
            .init(id: "q2", text: "How were the trade secrets obtained, and where were they sent?"),
            .init(id: "q3", text: "What maximum penalty does each defendant face?"),
        ]),
        Case(id: "journalist", title: "State Department passport files — false statements", files: pack(["journalist-press-release.txt"]), questions: [
            .init(id: "q1", text: "What did Brooke E. Reyna plead guilty to?"),
            .init(id: "q2", text: "What exactly was the false statement she made to the investigators?"),
            .init(id: "q3", text: "How many passport applications did Reyna view without reason, and over what period?"),
        ]),
        Case(id: "researcher", title: "Grant fraud scheme", files: pack(["researcher-press-release.txt"]), questions: [
            .init(id: "q1", text: "Who was charged in the grant fraud scheme?"),
            .init(id: "q2", text: "How much did the business owners pay up front, and what total cost were they told?"),
            .init(id: "q3", text: "Which company did the defendants claim to represent, and whom did they actually represent?"),
        ]),
        Case(id: "siu", title: "Staged automobile accident scheme", files: pack(["siu-press-release.txt"]), questions: [
            .init(id: "q1", text: "When did Yanet Hernandez plead guilty, and when is she scheduled to be sentenced?"),
            .init(id: "q2", text: "How much restitution has been ordered so far?"),
            .init(id: "q3", text: "How many defendants have been charged in Operation Sledgehammer, and how many of them federally?"),
        ]),
        Case(id: "compliance", title: "Keepseagle false claim — Patrick Charles Thomas", files: pack(["compliance-press-release.txt"]), questions: [
            .init(id: "q1", text: "How much does the United States seek to recover from Patrick Charles Thomas?"),
            .init(id: "q2", text: "What did Thomas receive on his Keepseagle claim, and what was it worth in total?"),
            .init(id: "q3", text: "What contradicts Thomas's claim that he complained about discrimination at the time?"),
            .init(id: "q4", text: "What sentence did Thomas receive in the criminal case, and for what offence?"),
        ]),
        Case(id: "lawyer", title: "Corporation of America v. McLaughlin", files: pack(["lawyer-decision.txt"]), questions: [
            .init(id: "q1", text: "When was Corporation of America v. McLaughlin decided, by which court, and under which docket number?"),
            .init(id: "q2", text: "Which judge wrote the opinion, and did any judge dissent?"),
            .init(id: "q3", text: "What was the outcome of the appeal?"),
        ]),
        Case(id: "genealogist", title: "Estate of Cervin v. Commissioner", files: pack(["genealogist-decision.txt"]), questions: [
            .init(id: "q1", text: "When was Estate of Cervin v. Commissioner decided, by which court, and under which docket number?"),
            .init(id: "q2", text: "Which judge wrote the opinion?"),
            .init(id: "q3", text: "What share of the life insurance proceeds must be included in the gross estate, and does the court of appeals agree with the Tax Court on it?"),
        ]),
        Case(id: "individual", title: "NTSB SEA08LA057 — mid-air collision at Sonoma", files: pack(["individual-analysis.txt", "individual-factual.txt", "individual-probable-cause.txt", "individual-report-page-1.txt"]), questions: [
            .init(id: "q1", text: "When and where did the collision happen?"),
            .init(id: "q2", text: "What was the probable cause of the accident?"),
            .init(id: "q3", text: "Which aircraft were involved, and what damage did each sustain?"),
            .init(id: "q4", text: "Do the two pilots' accounts differ about the runway or about who was warned?"),
        ]),
        Case(id: "inv104", title: "Was Kestrova Supplies paid twice for INV-104?", files: {
            let temp = FileManager.default.temporaryDirectory.appendingPathComponent("aee-inv104-\(UUID().uuidString)", isDirectory: true)
            defer { try? FileManager.default.removeItem(at: temp) }
            let written = try SupplierINV104Fixture.materialise(from: inv104Source, into: temp)
            return try written.keys.sorted().map { ($0, try Data(contentsOf: written[$0]!)) }
        }, questions: [
            .init(id: "q1", text: "Was Kestrova Supplies paid twice for invoice INV-104?"),
            .init(id: "q2", text: "How much was paid to Kestrova in March 2026, how much came back, and what is the net outflow?"),
            .init(id: "q3", text: "Is finding 2 of forensic report FR-12 still standing?"),
            .init(id: "q4", text: "Who approved the second payment, KS-77985?"),
            .init(id: "q5", text: "Is the Arjun Mehta in the newsletter the same person who signed the invoice?"),
        ]),
    ]

    /// AI-50 — the hard multi-document cases (Fixtures/AgentEvalHard/<case>/, every file of the folder in name order).
    static let hardFixtures = repoRoot.appendingPathComponent("KalsmritikoshTests/Fixtures/AgentEvalHard", isDirectory: true)

    static func folder(_ caseID: String) -> () throws -> [(String, Data)] { folder(cid: caseID, in: hardFixtures) }

    static func folder(cid caseID: String, in base: URL) -> () throws -> [(String, Data)] {
        {
            let dir = base.appendingPathComponent(caseID, isDirectory: true)
            let names = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { !$0.hasPrefix(".") }.sorted()
            return try names.map { ($0, try Data(contentsOf: dir.appendingPathComponent($0))) }
        }
    }

    /// The hard set: five written multi-document cases (money across several accounts with a round trip, a witness who
    /// later corrects a statement, an email whose date contradicts a ledger, a shell company whose person is spelt two
    /// ways, one amount written two ways, and a question the documents do not answer) plus two of the 2026-11-23 real
    /// cases unchanged as controls. The questions live only here and inside their question requests; the answer keys are
    /// kept outside the repository.
    static let hardCases: [Case] = [
        Case(id: "hard-harbor", title: "Northgate harbour dredging contract", files: folder("hard-harbor"), questions: [
            .init(id: "q1", text: "Where did the $180,000 that Deepline Dredging paid to Bluewater Marine Consulting go?"),
            .init(id: "q2", text: "After any money that came back, how much did Deepline pay Bluewater in net terms?"),
            .init(id: "q3", text: "When did Deepline pay Bluewater, and do the records agree on the date?"),
            .init(id: "q4", text: "Was Daniel Okafor at the bid scoring meeting on 2 February 2026?"),
            .init(id: "q5", text: "Who is behind Bluewater Marine Consulting, and does that person appear under more than one name?"),
            .init(id: "q6", text: "Do the documents disagree about the value of the dredging contract?"),
            .init(id: "q7", text: "How much of the contract price has the Port Authority paid Deepline so far?"),
            .init(id: "q8", text: "Who is the trustee or beneficiary of the Okafor Family Trust?"),
        ]),
        Case(id: "hard-meridian", title: "Meridian Children's Literacy Trust reading kits", files: folder("hard-meridian"), questions: [
            .init(id: "q1", text: "Where did the £310,000 the charity paid Larkfield Educational Supplies go?"),
            .init(id: "q2", text: "What was the charity's net outflow to Larkfield, and what was the £100,000 \"donation\"?"),
            .init(id: "q3", text: "When was the Larkfield invoice paid, and do the records agree?"),
            .init(id: "q4", text: "Did Larkfield deliver anything, and how much?"),
            .init(id: "q5", text: "Who controls Larkfield Educational Supplies, and is that person named in more than one way?"),
            .init(id: "q6", text: "Is there any discrepancy in the amount of the Hollins Foundation grant?"),
            .init(id: "q7", text: "How many reading kits did Larkfield actually deliver?"),
            .init(id: "q8", text: "Who owns Garside & Co Bookkeeping?"),
        ]),
        Case(id: "hard-solace", title: "Solace hospital ventilator purchase", files: folder("hard-solace"), questions: [
            .init(id: "q1", text: "Trace the ventilator advance after it reached Vitalair Medisystems. Where did the money go?"),
            .init(id: "q2", text: "How much more did the hospital pay than the manufacturer's own price for the same ventilators?"),
            .init(id: "q3", text: "Was the purchase approved by the purchase committee before the advance was paid?"),
            .init(id: "q4", text: "How many ventilators arrived, and when?"),
            .init(id: "q5", text: "Who is behind Vitalair Medisystems, and is anyone named in more than one way?"),
            .init(id: "q6", text: "Do the purchase order, the board note and Vitalair's invoice agree on the amount of the advance?"),
            .init(id: "q7", text: "Is Lata Menon related to Dr. Anil Menon?"),
            .init(id: "q8", text: "How much did Medline Traders keep from its dealings with Vitalair?"),
        ]),
        Case(id: "hard-vantage", title: "Vantage Quay escrow deposits", files: folder("hard-vantage"), questions: [
            .init(id: "q1", text: "Trace the €600,000 released from the solicitors' client account. Where did it go?"),
            .init(id: "q2", text: "How much of the buyers' deposits is missing from the client account?"),
            .init(id: "q3", text: "Were all the deposits intact on 30 September 2026, as Declan Hanley told the Law Society?"),
            .init(id: "q4", text: "When was the €600,000 released, and do the records agree?"),
            .init(id: "q5", text: "Who instructed the release of the €600,000?"),
            .init(id: "q6", text: "Who is behind Ardmore Project Services and Tidewell Holdings, and is that person named in more than one way?"),
            .init(id: "q7", text: "Do the documents agree on the total of the buyers' deposits?"),
            .init(id: "q8", text: "Who are the shareholders of Tidewell Holdings BV?"),
        ]),
        Case(id: "hard-kiln", title: "Kiln Street warehouse fire claim", files: folder("hard-kiln"), questions: [
            .init(id: "q1", text: "Trace the money that moved between Bradley Kerr, Pemberton Wholesale and Kiln Street Logistics."),
            .init(id: "q2", text: "Who owned stock lots 14 to 39 when the fire broke out?"),
            .init(id: "q3", text: "When was the Pemberton sale agreed and paid, and does Bradley Kerr's account to the insurer agree?"),
            .init(id: "q4", text: "Was stock removed from the warehouse before the fire?"),
            .init(id: "q5", text: "Who is behind Pemberton Wholesale, and is he named in more than one way?"),
            .init(id: "q6", text: "Do the claim documents agree on the amount claimed, and how much has the insurer paid?"),
            .init(id: "q7", text: "What caused the fire?"),
            .init(id: "q8", text: "Who drove the truck that Lachlan Doyle saw at the warehouse?"),
        ]),
    ] + cases.filter { ["forensic", "individual"].contains($0.id) }   // controls: DOJ and NTSB, unchanged

    /// AI-50 fair run 3 — six NEW real, solved, public cases (Fixtures/AgentEvalReal3/<case>/, every file in name order;
    /// sources and licences in Fixtures/AgentEvalReal3/REAL3_SOURCES.md): three DOJ matters with several related releases,
    /// one SEC litigation-release series, one Caselaw Access Project decision, one NTSB investigation. The last question of
    /// each case is one the documents do not answer. The answer keys are kept outside the repository.
    static let real3Fixtures = repoRoot.appendingPathComponent("KalsmritikoshTests/Fixtures/AgentEvalReal3", isDirectory: true)

    static let real3Cases: [Case] = [
        Case(id: "real3-jha", title: "Morgan State professor — NSF grant fraud and stipend kickbacks", files: folder(cid: "real3-jha", in: real3Fixtures), questions: [
            .init(id: "q1", text: "How much grant money did Manoj Kumar Jha fraudulently obtain from the National Science Foundation, and how much more did he try to obtain?"),
            .init(id: "q2", text: "Through which company did Jha seek the grant funds, and what was his role in it?"),
            .init(id: "q3", text: "What did Jha falsely represent in his funding applications?"),
            .init(id: "q4", text: "How did money from the students' stipends come back to Jha, and how much reached his own account?"),
            .init(id: "q5", text: "What records did Jha give the NSF Inspector General's office, and what was wrong with them?"),
            .init(id: "q6", text: "When was Jha sentenced, was that the date first scheduled, and what sentence did he receive?"),
            .init(id: "q7", text: "Which Morgan State professor did Jha name as ATRC's Senior Scientific Advisor?"),
        ]),
        Case(id: "real3-archcoal", title: "Arch Coal Mountain Laurel kickback scheme", files: folder(cid: "real3-archcoal", in: real3Fixtures), questions: [
            .init(id: "q1", text: "Who was the Mountain Laurel general manager who received the kickbacks, and which vendors paid him?"),
            .init(id: "q2", text: "How much did Alvis Porter pay in kickbacks, and how did the monthly amount change?"),
            .init(id: "q3", text: "How did Scott Ellis and Stephen Herndon raise the cash for the kickbacks, and how much did they structure and pay?"),
            .init(id: "q4", text: "Ronald Barnette paid about $300,000 in kickbacks; how much did he forfeit, to whom, and what was his sentence?"),
            .init(id: "q5", text: "What sentences did Gary Griffith and Chadwick Lusk receive, and what restitution was ordered?"),
            .init(id: "q6", text: "How much did Gary Roeher pay in kickbacks, and do the releases agree on the amount?"),
            .init(id: "q7", text: "When was Gary Roeher scheduled to be sentenced, and what sentence did he actually receive and when?"),
            .init(id: "q8", text: "What sentence did David Runyon receive?"),
        ]),
        Case(id: "real3-carpenter", title: "Carissa Carpenter — movie studio investment scam", files: folder(cid: "real3-carpenter", in: real3Fixtures), questions: [
            .init(id: "q1", text: "What was Carissa Carpenter charged with in the indictment, and what did she plead guilty to?"),
            .init(id: "q2", text: "How much did investors, firms and municipalities lose, and what restitution was ordered?"),
            .init(id: "q3", text: "Where did Carpenter say the movie studio would be built?"),
            .init(id: "q4", text: "What did Carpenter tell the FBI agent in July 2013, and do the releases describe it the same way?"),
            .init(id: "q5", text: "When was Carpenter sentenced, by which judge, and to what?"),
            .init(id: "q6", text: "How did Carpenter actually use the investors' money, and what had she claimed about her own investment?"),
            .init(id: "q7", text: "Who were the two Hollywood producers Carpenter claimed had committed to her Lathrop project?"),
        ]),
        Case(id: "real3-k2", title: "SEC v. K2 Unlimited, 211 Ventures, Glatfelter, Rice and Anderson", files: folder(cid: "real3-k2", in: real3Fixtures), questions: [
            .init(id: "q1", text: "Who did the SEC charge in this case, and when and where was the complaint filed?"),
            .init(id: "q2", text: "How much were investors defrauded of in the two schemes?"),
            .init(id: "q3", text: "What did the court order 211 Ventures and Robert Anderson to pay, and when?"),
            .init(id: "q4", text: "What did Robert Rice's final judgment require, and do its parts add up to the stated total?"),
            .init(id: "q5", text: "How was Diane Glatfelter's disgorgement dealt with, and what happened in her criminal case?"),
            .init(id: "q6", text: "Who owns 211 Ventures and K2 Unlimited, and is any defendant named in more than one way?"),
            .init(id: "q7", text: "What was the E-Trust scheme and who ran it?"),
            .init(id: "q8", text: "How many investors did the defendants defraud?"),
        ]),
        Case(id: "real3-valenti", title: "United States v. Valenti, 60 F.3d 941 (2d Cir. 1995)", files: folder(cid: "real3-valenti", in: real3Fixtures), questions: [
            .init(id: "q1", text: "When was United States v. Valenti decided, by which court, under which docket number, and who wrote the opinion?"),
            .init(id: "q2", text: "How did John Valenti take the Association's money during the period in the indictment, and how much?"),
            .init(id: "q3", text: "Why was the loss set at $122,466 when the checks totalled $63,466?"),
            .init(id: "q4", text: "Was the $24,000 Valenti put into the Association's account a loan he could repay himself from its funds?"),
            .init(id: "q5", text: "Do the witnesses agree on whether Morris Shamos agreed to pay Valenti $2,000 a month?"),
            .init(id: "q6", text: "How did the embezzlement come to light?"),
            .init(id: "q7", text: "What sentence did Valenti receive, and what did the court of appeals decide?"),
            .init(id: "q8", text: "How much of the $122,466 has Valenti repaid?"),
        ]),
        Case(id: "real3-jfk", title: "NTSB DCA24FA164 — JFK runway 4L incursion", files: folder(cid: "real3-jfk", in: real3Fixtures), questions: [
            .init(id: "q1", text: "When and where did the runway incursion happen, and which aircraft were involved?"),
            .init(id: "q2", text: "What was the probable cause of the incident?"),
            .init(id: "q3", text: "How fast was SWR17K when it rejected the takeoff, and how close was the nearest crossing aircraft?"),
            .init(id: "q4", text: "Do the two local controllers' accounts of the crossing coordination differ?"),
            .init(id: "q5", text: "Why did the ASDE-X system not alarm?"),
            .init(id: "q6", text: "What did JFK's procedures require for runway crossings, and how did the controllers' phraseology differ?"),
            .init(id: "q7", text: "What experience did the two local controllers have, and is anything in the report's description of them inconsistent?"),
            .init(id: "q8", text: "Was either controller disciplined or decertified after the incident?"),
        ]),
    ]

    /// AI-50 fair run 4 — six more NEW real, solved, public cases (Fixtures/AgentEvalReal4/<case>/, every file in name order;
    /// sources and licences in Fixtures/AgentEvalReal4/REAL4_SOURCES.md): two DOJ matters from indictment/complaint to
    /// sentencing, one SEC litigation-release series, one CFTC complaint + judgment pair, one Caselaw Access Project decision,
    /// one NTSB investigation. The last question of each case is one the documents do not answer. The answer keys are kept
    /// outside the repository.
    static let real4Fixtures = repoRoot.appendingPathComponent("KalsmritikoshTests/Fixtures/AgentEvalReal4", isDirectory: true)

    static let real4Cases: [Case] = [
        Case(id: "real4-newark", title: "Newark Watershed Conservation and Development Corp. kickback scheme", files: folder(cid: "real4-newark", in: real4Fixtures), questions: [
            .init(id: "q1", text: "How much did Donald Bernard Sr. receive in kickbacks, and do the releases agree on the amount?"),
            .init(id: "q2", text: "Trace the money from the NWCDC through James Porter's companies: how much did the companies receive, and how much went to Bernard and to Brashear?"),
            .init(id: "q3", text: "How much did Giacomo DeRosa pay, to whom and through whom, and how much of it reached Linda Watkins Brashear?"),
            .init(id: "q4", text: "What sentences did Bernard, Porter, Brashear and DeRosa receive, and when?"),
            .init(id: "q5", text: "When were Porter and Brashear first scheduled to be sentenced, and when were they actually sentenced?"),
            .init(id: "q6", text: "Where did Donald Bernard Sr. live and what was his role at the NWCDC, and do the releases describe these the same way?"),
            .init(id: "q7", text: "How much did Brashear admit taking in kickbacks, and do the amounts from the individual payers add up to that figure?"),
            .init(id: "q8", text: "How much restitution was Donald Bernard Sr. ordered to pay?"),
        ]),
        Case(id: "real4-leondi", title: "Kevin Leondi — Army contracting bribes and kickbacks", files: folder(cid: "real4-leondi", in: real4Fixtures), questions: [
            .init(id: "q1", text: "Who is Kevin Leondi, where does he live, and where did he work?"),
            .init(id: "q2", text: "How much did Leondi accept in bribes, and do the releases agree on the amount?"),
            .init(id: "q3", text: "How much in kickbacks did Leondi steer from Grassie to Conway, and do the releases agree?"),
            .init(id: "q4", text: "Who are \"Contractor No. 1\" and \"Project Manager No. 1\" in the March 2017 release?"),
            .init(id: "q5", text: "When was Leondi sentenced, was that the date first scheduled, and what sentence did he receive?"),
            .init(id: "q6", text: "What was Leondi charged with, and what did he plead guilty to?"),
            .init(id: "q7", text: "Is the arsenal named the same way in every release, and is it the same place?"),
            .init(id: "q8", text: "What sentences did George Grassie and James Conway receive?"),
        ]),
        Case(id: "real4-mayfield", title: "SEC v. MayfieldGentry Realty Advisors — Detroit police and fire pension theft", files: folder(cid: "real4-mayfield", in: real4Fixtures), questions: [
            .init(id: "q1", text: "How much did Chauncey Mayfield take from the Detroit police and fire pension fund, and what did he do with it?"),
            .init(id: "q2", text: "Which other MayfieldGentry executives were charged, and what position did each hold?"),
            .init(id: "q3", text: "What civil penalties were the four executives ordered to pay, when, and what is the total?"),
            .init(id: "q4", text: "Is the chief investment officer named the same way throughout the releases?"),
            .init(id: "q5", text: "When did the pension fund learn of the theft, and what did it do?"),
            .init(id: "q6", text: "What did Diaz and Matthews tell the trustees at the 2011 budget meeting, and what did they leave out?"),
            .init(id: "q7", text: "Did the executives' plan to repay the pension fund succeed, and what did Mayfield and his firm agree to pay?"),
            .init(id: "q8", text: "What sentence did Mayfield receive in the parallel criminal case?"),
        ]),
        Case(id: "real4-4x", title: "CFTC v. 4X Solutions and Whileon Chay — forex Ponzi scheme", files: folder(cid: "real4-4x", in: real4Fixtures), questions: [
            .init(id: "q1", text: "How much did 4X Solutions and Whileon Chay take in from pool participants, and from how many participants?"),
            .init(id: "q2", text: "Where did the pool participants' money go? Account for the amount taken in."),
            .init(id: "q3", text: "Do the 2013 and 2016 releases agree on the trading losses and the amount misappropriated?"),
            .init(id: "q4", text: "What did the court order, when, and how was the civil monetary penalty calculated?"),
            .init(id: "q5", text: "What did Chay and 4X tell prospective participants, and how did they hide the losses?"),
            .init(id: "q6", text: "How much restitution was ordered for the defrauded pool participants?"),
        ]),
        Case(id: "real4-stoddard", title: "United States v. Stoddard, 150 F.3d 1140 (9th Cir. 1998)", files: folder(cid: "real4-stoddard", in: real4Fixtures), questions: [
            .init(id: "q1", text: "When was United States v. Stoddard decided, by which court, under which docket number, and who wrote the opinion?"),
            .init(id: "q2", text: "Trace the $30,000 Gold River Investments deposited in escrow. Where did it go?"),
            .init(id: "q3", text: "How much profit did Stoddard make on the two properties, and does it match the restitution the district court ordered?"),
            .init(id: "q4", text: "When Daybell asked for the escrow money back, what did Stoddard pay back into escrow, and does it match the refund he asked for?"),
            .init(id: "q5", text: "Is the seller of Laguna Estates named the same way throughout the opinion?"),
            .init(id: "q6", text: "When does the court say the offense was discovered, and do the facts it recites support that date?"),
            .init(id: "q7", text: "What did the court of appeals decide about the restitution order, and did all three judges agree?"),
            .init(id: "q8", text: "How long a prison sentence did Stoddard receive?"),
        ]),
        Case(id: "real4-autoland", title: "NTSB DCA24LA328 — Cirrus SF50 object strike and Emergency Autoland activation", files: folder(cid: "real4-autoland", in: real4Fixtures), questions: [
            .init(id: "q1", text: "When and where did the incident happen, and which aircraft was involved?"),
            .init(id: "q2", text: "What was the probable cause of the incident?"),
            .init(id: "q3", text: "Where did the flight depart from, and do the parts of the report agree?"),
            .init(id: "q4", text: "Did the pilot press the Emergency Autoland button or the autopilot disconnect button, and does the recorded data agree with his account?"),
            .init(id: "q5", text: "What did the airplane strike, and why did the pilot's first idea not fit the evidence?"),
            .init(id: "q6", text: "How high and how fast was the airplane when the Emergency Autoland activated, and do the report's figures agree?"),
            .init(id: "q7", text: "What software defects did the manufacturer find?"),
            .init(id: "q8", text: "Who was operating the drone or model aircraft that struck N442CV?"),
        ]),
    ]

    /// AI-50 fair run 5 — six NEW international real, solved, openly licensed public cases (Fixtures/AgentEvalIntl5/<case>/,
    /// every file in name order; sources, licences and attribution statements in Fixtures/AgentEvalIntl5/INTL5_SOURCES.md):
    /// two UK Serious Fraud Office matters and one Insolvency Service matter (OGL v3.0), two ASIC matters (CC BY 4.0) and
    /// one European Commission cartel matter (Commission Decision 2011/833/EU). Pounds, Australian dollars and euros,
    /// day-first dates, UK/Australian/EU naming. The last question of each case is one the documents do not answer. The
    /// answer keys are kept outside the repository.
    static let intl5Fixtures = repoRoot.appendingPathComponent("KalsmritikoshTests/Fixtures/AgentEvalIntl5", isDirectory: true)

    static let intl5Cases: [Case] = [
        Case(id: "intl5-cook", title: "SFO — Jeffrey Cook, former MoD official, SANGCOM kickbacks", files: folder(cid: "intl5-cook", in: intl5Fixtures), questions: [
            .init(id: "q1", text: "How much did Jeffrey Cook receive in kickbacks, in what form, and do the two releases describe it the same way?"),
            .init(id: "q2", text: "How much was ME Consultants Ltd paid for its reports, and how did part of that money reach Cook?"),
            .init(id: "q3", text: "When was Cook convicted, when was he due to be sentenced, and what sentence did he receive?"),
            .init(id: "q4", text: "What was Cook's position when he commissioned the reports, and what was the SANGCOM project?"),
            .init(id: "q5", text: "What happened to GPT Special Project Management Ltd, and how was Cook connected to it?"),
            .init(id: "q6", text: "Does the confiscation order match the value of the kickbacks Cook received?"),
            .init(id: "q7", text: "How much of the confiscation order has Cook paid so far?"),
        ]),
        Case(id: "intl5-ethical", title: "SFO — Ethical Forestry Limited £70 million investment fraud", files: folder(cid: "intl5-ethical", in: intl5Fixtures), questions: [
            .init(id: "q1", text: "Who was convicted in the Ethical Forestry case, of what, and when — after a trial or on guilty pleas?"),
            .init(id: "q2", text: "What were the directors originally charged with, and how did their pleas change?"),
            .init(id: "q3", text: "When were the defendants expected to be sentenced, and when were they actually sentenced?"),
            .init(id: "q4", text: "What sentence did each director receive, and does the combined prison term stated add up?"),
            .init(id: "q5", text: "Where did the investors' money go?"),
            .init(id: "q6", text: "How did Ethical Forestry's call centre persuade people to invest?"),
            .init(id: "q7", text: "How many people were defrauded and of how much, and do the documents agree on the number?"),
            .init(id: "q8", text: "How much compensation has the court ordered the directors to pay the victims?"),
        ]),
        Case(id: "intl5-barclays", title: "Insolvency Service — £13.9 million Barclays overdraft scheme (Dylan, Antrobus, Mason)", files: folder(cid: "intl5-barclays", in: intl5Fixtures), questions: [
            .init(id: "q1", text: "Trace the £13.9 million that reached Oldcoft Ltd's current account: where did it come from and where did it go?"),
            .init(id: "q2", text: "Which companies did Jack Mason and Daryl Dylan direct, and how much was moved through them?"),
            .init(id: "q3", text: "What director bans did the four men receive, when does each start, and does the combined 38 years add up?"),
            .init(id: "q4", text: "When was David Antrobus declared bankrupt, and do the releases agree?"),
            .init(id: "q5", text: "What were Oldcoft Ltd and Old3 Ltd called at the time, and are they named consistently across the releases?"),
            .init(id: "q6", text: "What prison sentences did Scott Dylan, Antrobus and Mason receive, and have they served them?"),
            .init(id: "q7", text: "What was Scott Dylan's earlier disqualification about?"),
            .init(id: "q8", text: "How much has Barclays recovered from the liquidation of Oldcoft Ltd?"),
        ]),
        Case(id: "intl5-berndale", title: "ASIC — Berndale Capital Securities directors Stavro D'Amore and Daniel Kirby", files: folder(cid: "intl5-berndale", in: intl5Fixtures), questions: [
            .init(id: "q1", text: "How much did Stavro D'Amore misuse in company funds, and do the releases agree on the amount?"),
            .init(id: "q2", text: "When was Daniel Kirby sentenced, and do the releases agree on the date?"),
            .init(id: "q3", text: "When and in which court did Kirby plead guilty, and do the releases agree?"),
            .init(id: "q4", text: "What sentences did Kirby and D'Amore receive?"),
            .init(id: "q5", text: "When was D'Amore's sentence hearing listed, and when was he actually sentenced?"),
            .init(id: "q6", text: "What was D'Amore originally charged with, and what did he plead guilty to?"),
            .init(id: "q7", text: "Which judge sentenced Kirby and D'Amore, and is the judge named the same way throughout?"),
            .init(id: "q8", text: "How much of the money owed to former Berndale clients has been repaid?"),
        ]),
        Case(id: "intl5-siddiqui", title: "ASIC — Usman Siddiqui, Equitable Financial Solutions", files: folder(cid: "intl5-siddiqui", in: intl5Fixtures), questions: [
            .init(id: "q1", text: "How much did Usman Siddiqui divert from Equitable Financial Solutions, over what period, and where did it go?"),
            .init(id: "q2", text: "How many counts was Siddiqui charged with, and how many did he plead guilty to?"),
            .init(id: "q3", text: "What travel restrictions did the court place on Siddiqui, and when?"),
            .init(id: "q4", text: "When was Siddiqui's trial listed, and what happened instead?"),
            .init(id: "q5", text: "What sentence did Siddiqui receive, from which court and judge, and when?"),
            .init(id: "q6", text: "What was the company's financial position when Siddiqui made the transfers?"),
            .init(id: "q7", text: "When was Siddiqui charged, and do the releases agree on the date?"),
            .init(id: "q8", text: "In which country were Siddiqui's overseas accounts held?"),
        ]),
        Case(id: "intl5-eurocartel", title: "European Commission — euro interest rate derivatives (EURIBOR) cartel", files: folder(cid: "intl5-eurocartel", in: intl5Fixtures), questions: [
            .init(id: "q1", text: "Which banks took part in the euro interest rate derivatives cartel, and when did it operate?"),
            .init(id: "q2", text: "What fine did each bank receive for the euro cartel across the two decisions, and what is the total?"),
            .init(id: "q3", text: "Does the €485 million in the 2016 release match the fines listed for the three banks?"),
            .init(id: "q4", text: "Does the 2013 total of the fines match the individual fines listed for the euro and yen cartels?"),
            .init(id: "q5", text: "Why was Barclays not fined, and how much did it avoid?"),
            .init(id: "q6", text: "Was any of the 2013 fines changed afterwards, and why?"),
            .init(id: "q7", text: "Which banks were fined in both the 2013 and the 2016 decisions, and for what?"),
            .init(id: "q8", text: "Did any of the banks fined in 2016 appeal, and with what result?"),
        ]),
    ]

    /// AI-50 fair run 6 — six NEW real, solved, openly licensed public cases from domains and countries the eval had not
    /// covered (Fixtures/AgentEvalMix6/<case>/, every file in name order; sources, licences and attribution statements in
    /// Fixtures/AgentEvalMix6/MIX6_SOURCES.md): a DOJ health-care fraud, a UK CPS insurance ("crash for cash") fraud, a DOJ
    /// business email compromise, a Canadian Competition Bureau procurement bid-rigging case, a New Zealand SFO case, and a
    /// UK SFO bribery case with pounds and US dollars. The last question of each case is one the documents do not answer.
    /// The answer keys are kept outside the repository.
    static let mix6Fixtures = repoRoot.appendingPathComponent("KalsmritikoshTests/Fixtures/AgentEvalMix6", isDirectory: true)

    static let mix6Cases: [Case] = [
        Case(id: "mix6-midway", title: "DOJ — Midway Medical Center HIV infusion clinic Medicare fraud (Miami)", files: folder(cid: "mix6-midway", in: mix6Fixtures), questions: [
            .init(id: "q1", text: "How much did Midway Medical bill Medicare, over what period, and how much did Medicare pay on those claims?"),
            .init(id: "q2", text: "Who pleaded guilty in March 2009, and do the releases agree on who pleaded guilty?"),
            .init(id: "q3", text: "What sentence and restitution did each sentenced defendant receive, and how much restitution was ordered in total on June 5, 2009?"),
            .init(id: "q4", text: "How were Midway's patients made to appear ill, who did it, and how was he paid?"),
            .init(id: "q5", text: "When was Roberto Rodriguez scheduled to be sentenced, and when was he actually sentenced and to what?"),
            .init(id: "q6", text: "How much in false claims did Rodriguez admit causing, and why does it differ from the $10 million in the scheme's description?"),
            .init(id: "q7", text: "Do the releases agree on the number of Medicare Fraud Strike Force cases and defendants?"),
            .init(id: "q8", text: "What sentence did Carmen Lourdes del Cueto receive?"),
        ]),
        Case(id: "mix6-bec", title: "DOJ — Evaldas Rimasauskas business email compromise scheme against two U.S. Internet companies", files: folder(cid: "mix6-bec", in: mix6Fixtures), questions: [
            .init(id: "q1", text: "How much did the victim companies wire to accounts Rimasauskas controlled, and do the releases agree on the amount?"),
            .init(id: "q2", text: "How did the scheme work: what company did Rimasauskas set up, where were its bank accounts, and where did the stolen money go?"),
            .init(id: "q3", text: "What was Rimasauskas charged with, what did he plead guilty to, and what maximum sentence was each charge said to carry?"),
            .init(id: "q4", text: "When was Rimasauskas scheduled to be sentenced, and when and to what was he actually sentenced?"),
            .init(id: "q5", text: "How much did the court order Rimasauskas to forfeit and to pay in restitution, and what do the two add up to?"),
            .init(id: "q6", text: "When was Rimasauskas arrested and extradited, and how old was he according to the releases?"),
            .init(id: "q7", text: "Which two U.S. Internet companies were the victims of the scheme?"),
        ]),
        Case(id: "mix6-crash", title: "CPS — 11 March 2016 staged 'crash for cash' with a Tesco van (Dehal, Kuldip Singh)", files: folder(cid: "mix6-crash", in: mix6Fixtures), questions: [
            .init(id: "q1", text: "What happened on 11 March 2016, and who was in the Citroen?"),
            .init(id: "q2", text: "How much was claimed after the 11 March 2016 crash, how much was paid, and do the releases agree?"),
            .init(id: "q3", text: "Who was prosecuted over the crash, and what was the outcome for each?"),
            .init(id: "q4", text: "Is Krishna Gnanaseelan named the same way in both releases?"),
            .init(id: "q5", text: "What false insurance claim did Kuldip Singh make through ADK Supreme, and how much did he receive?"),
            .init(id: "q6", text: "What did Kuldip Singh plead guilty to, when, and what sentence did he receive?"),
            .init(id: "q7", text: "When was Kuldip Singh dismissed from the police, and how did he come back to face trial?"),
            .init(id: "q8", text: "What sentence did Alper Emin receive?"),
        ]),
        Case(id: "mix6-brandon", title: "Competition Bureau Canada — Brandon, Manitoba social housing contract allocation", files: folder(cid: "mix6-brandon", in: mix6Fixtures), questions: [
            .init(id: "q1", text: "Who was charged in the Brandon case, when, and with what offences?"),
            .init(id: "q2", text: "How many contracts were manipulated and of what value, and do the two releases agree?"),
            .init(id: "q3", text: "What did the contractors plead guilty to, and how does it compare with the charges?"),
            .init(id: "q4", text: "What fine did each contractor receive, and do the fines add up to the combined amount stated?"),
            .init(id: "q5", text: "When and in which court did the contractors plead guilty?"),
            .init(id: "q6", text: "Over what period did the scheme run, and who awarded the contracts?"),
            .init(id: "q7", text: "Which companies did the five contractors own or work for?"),
        ]),
        Case(id: "mix6-sharma", title: "NZ Serious Fraud Office — Neha and Amandeep Sharma, Oranga Tamariki $2 million fraud", files: folder(cid: "mix6-sharma", in: mix6Fixtures), questions: [
            .init(id: "q1", text: "How much did Oranga Tamariki pay Divine Connection, and do the documents agree on the amount?"),
            .init(id: "q2", text: "How much money did the Sharmas send overseas, where, and when?"),
            .init(id: "q3", text: "What charges did each of the Sharmas plead guilty to, and do the documents agree?"),
            .init(id: "q4", text: "What sentences did the Sharmas receive, when, and in which court?"),
            .init(id: "q5", text: "When was the Sharmas' trial scheduled to start, and what happened instead?"),
            .init(id: "q6", text: "How much of the money went to third parties, and does the undue personal gain figure match?"),
            .init(id: "q7", text: "How did Neha Sharma obtain her jobs, and under what other name is she known?"),
            .init(id: "q8", text: "Have the restrained funds been returned to New Zealand?"),
        ]),
        Case(id: "mix6-glencore", title: "UK SFO — Glencore Energy (UK) Ltd bribery and the six former employees", files: folder(cid: "mix6-glencore", in: mix6Fixtures), questions: [
            .init(id: "q1", text: "What was Glencore Energy (UK) Ltd charged with, when, and what were the bribes worth?"),
            .init(id: "q2", text: "When did Glencore plead guilty, and when was it ordered to pay £280 million — does the case page agree with itself?"),
            .init(id: "q3", text: "Who was charged on 1 August 2024, and who was added later?"),
            .init(id: "q4", text: "How many former Glencore employees were charged, and do the documents agree?"),
            .init(id: "q5", text: "Which countries and period do the employees' charges concern, and who faces the invoice falsification charges?"),
            .init(id: "q6", text: "What happened at the 10 November 2025 hearing, and when is the trial?"),
            .init(id: "q7", text: "How does the £280 million Glencore was ordered to pay compare with the value of the bribes?"),
            .init(id: "q8", text: "Were the former Glencore employees convicted?"),
        ]),
    ]

    /// AI-50 fair run 7 — six NEW real, solved US public cases from fields the eval had not covered
    /// (Fixtures/AgentEvalUS7/<case>/, every file in name order; sources in Fixtures/AgentEvalUS7/US7_SOURCES.md; US
    /// Government works): cryptocurrency fraud (SDNY), tax-return-preparer fraud (DOJ Tax Division / IRS-CI), romance fraud
    /// (SD Ill.), vessel pollution (DOJ ENRD), soccer bribery (EDNY) and procurement bid-rigging (DOJ Antitrust). The last
    /// question of each case is one the documents do not answer. The answer keys are kept outside the repository.
    static let us7Fixtures = repoRoot.appendingPathComponent("KalsmritikoshTests/Fixtures/AgentEvalUS7", isDirectory: true)

    static let us7Cases: [Case] = [
        Case(id: "us7-airbit", title: "DOJ SDNY — AirBit Club cryptocurrency Ponzi scheme (Rodriguez, Dos Santos, Hughes)", files: folder(cid: "us7-airbit", in: us7Fixtures), questions: [
            .init(id: "q1", text: "Who was charged in the AirBit Club case in August 2020, who was added later, and with what was each charged?"),
            .init(id: "q2", text: "How much did the AirBit Club defendants launder, and do the releases agree on the amount?"),
            .init(id: "q3", text: "When was Pablo Renato Rodriguez scheduled to be sentenced, and when and to what was he actually sentenced?"),
            .init(id: "q4", text: "When did Gutemberg Dos Santos plead guilty, and how did he come to face the charges in the United States?"),
            .init(id: "q5", text: "What sentences did Scott Hughes, Cecilia Millan and Karina Chairez receive?"),
            .init(id: "q6", text: "What had Rodriguez and Dos Santos done before AirBit Club, and what was Hughes's part in it?"),
            .init(id: "q7", text: "What sentence did Jackie Aguilar receive?"),
        ]),
        Case(id: "us7-primetime", title: "DOJ Tax Division — Primetime Tax Services false-return scheme (Minneapolis)", files: folder(cid: "us7-primetime", in: us7Fixtures), questions: [
            .init(id: "q1", text: "Who was charged in the Primetime Tax Services case, and did the list of defendants change between the releases?"),
            .init(id: "q2", text: "For which years were the false returns filed, and do the releases agree?"),
            .init(id: "q3", text: "How long was the trial of Ishmael Kosh and Amadou Sangaray, and do the releases agree?"),
            .init(id: "q4", text: "When were Kosh and Sangaray scheduled to be sentenced, and when and to what were they actually sentenced?"),
            .init(id: "q5", text: "What happened with Francis Saygbay's trial, what did he plead guilty to, and what sentence did he receive?"),
            .init(id: "q6", text: "How did the defendants take money from their customers' refunds?"),
            .init(id: "q7", text: "What tax loss did the court find, and how many false federal and state returns were prepared?"),
            .init(id: "q8", text: "What sentences did Chatonda Khofi and David Mwangi receive?"),
        ]),
        Case(id: "us7-sunmola", title: "DOJ SD Illinois — Olayinka Ilumsa Sunmola online romance scam", files: folder(cid: "us7-sunmola", in: us7Fixtures), questions: [
            .init(id: "q1", text: "What was Olayinka Ilumsa Sunmola charged with, and when and where was he arrested?"),
            .init(id: "q2", text: "When and how did Sunmola plead guilty, and do the two releases describe the plea the same way?"),
            .init(id: "q3", text: "When was Sunmola scheduled to be sentenced, and when and to what was he actually sentenced?"),
            .init(id: "q4", text: "How many women did Sunmola target, and do the releases agree on the number?"),
            .init(id: "q5", text: "How much did the victims lose, how much restitution was ordered, and how much has been recovered so far?"),
            .init(id: "q6", text: "How did the money and goods reach Sunmola?"),
            .init(id: "q7", text: "What maximum penalty did Sunmola face, and why was no supervised release ordered?"),
            .init(id: "q8", text: "Who were Sunmola's associates in South Africa, and what happened to them?"),
        ]),
        Case(id: "us7-evridiki", title: "DOJ ENRD — oil tanker M/T Evridiki pollution cover-up (Liquimar, Vastardis)", files: folder(cid: "us7-evridiki", in: us7Fixtures), questions: [
            .init(id: "q1", text: "Who was charged over the M/T Evridiki, when, and with what?"),
            .init(id: "q2", text: "Under which country's flag was the Evridiki registered, and do the releases agree?"),
            .init(id: "q3", text: "How did Nikolaos Vastardis trick the oil content meter, and how was it found out?"),
            .init(id: "q4", text: "When did the Coast Guard inspect the Evridiki, and do the releases agree on the date?"),
            .init(id: "q5", text: "What sentence did the two companies receive, and do the individual fines add up to the total?"),
            .init(id: "q6", text: "What did the government show at sentencing about forged certificates?"),
            .init(id: "q7", text: "Is the ship's management company named the same way in every release, and what happened to Vastardis's conviction on appeal?"),
            .init(id: "q8", text: "What sentence did Nikolaos Vastardis receive?"),
        ]),
        Case(id: "us7-fifa", title: "DOJ EDNY — FIFA bribery trial of Juan Ángel Napout, José Maria Marin and Manuel Burga", files: folder(cid: "us7-fifa", in: us7Fixtures), questions: [
            .init(id: "q1", text: "Who was tried in the FIFA case, on what date was each verdict returned, and what was each defendant convicted of?"),
            .init(id: "q2", text: "Why was Manuel Burga tried on only one count, and what was the outcome?"),
            .init(id: "q3", text: "What positions did Napout and Marin hold when they were arrested, and when were they arrested?"),
            .init(id: "q4", text: "For which tournaments did Napout and Marin accept bribes, and do the releases list the same tournaments?"),
            .init(id: "q5", text: "What sentences did Marin and Napout receive, and how much did each have to pay in forfeiture and fines together?"),
            .init(id: "q6", text: "How much have defendants and companies agreed to forfeit in this and related cases, and how much had been collected?"),
            .init(id: "q7", text: "Is Juan Ángel Napout's name written the same way in every release, and is it the same person?"),
            .init(id: "q8", text: "How much restitution was each of Napout and Marin ordered to pay?"),
        ]),
        Case(id: "us7-kfuel", title: "DOJ Antitrust — bid rigging on fuel supply contracts for U.S. military bases in South Korea", files: folder(cid: "us7-kfuel", in: us7Fixtures), questions: [
            .init(id: "q1", text: "Which companies agreed to plead guilty in the South Korea fuel supply bid-rigging case, when, and what criminal fines did they agree to pay?"),
            .init(id: "q2", text: "What did SK Energy, GS Caltex and Hanjin agree to pay in the civil settlements, and do the amounts add up to the total stated?"),
            .init(id: "q3", text: "The April 2020 release says the earlier civil settlements total over $205 million. Does that match the amounts in the 2018 and 2019 releases?"),
            .init(id: "q4", text: "Who are the seven individuals charged in the superseding indictment, and what was each charged with?"),
            .init(id: "q5", text: "When was the superseding indictment returned and unsealed, and over what period did the conspiracy run?"),
            .init(id: "q6", text: "Are Hee-Soo Kim and Byung Kuk Kim the same person?"),
            .init(id: "q7", text: "How did the investigation begin, and what did Jier Shin Korea and Sang Joo Lee agree to?"),
            .init(id: "q8", text: "How much was SK Energy's own criminal fine?"),
        ]),
    ]

    /// AI-50 fair run 8 — six NEW real, solved US public cases from fields the eval had not covered
    /// (Fixtures/AgentEvalNew8/<case>/, every file in name order; sources in Fixtures/AgentEvalNew8/NEW8_SOURCES.md; US
    /// Government works): rhino horn and ivory trafficking (SDNY), the Sodinokibi/REvil ransomware case (DOJ Criminal
    /// Division), an art-gallery fraud (SDNY), foreign and straw campaign donations (SDNY), PPP loan fraud (ND Okla.) and the
    /// Peanut Corporation of America salmonella case (DOJ Civil Division). The last question of each case is one the documents
    /// do not answer. The answer keys are kept outside the repository.
    static let new8Fixtures = repoRoot.appendingPathComponent("KalsmritikoshTests/Fixtures/AgentEvalNew8", isDirectory: true)

    static let new8Cases: [Case] = [
        Case(id: "new8-wildlife", title: "DOJ SDNY — rhino horn and elephant ivory trafficking enterprise (Kromah, Cherif, Surur, Ahmed, Saleh)", files: folder(cid: "new8-wildlife", in: new8Fixtures), questions: [
            .init(id: "q1", text: "Who was charged in the June 2019 indictment, and with which counts exactly?"),
            .init(id: "q2", text: "The indictment release values the wildlife at 'more than $7 million'. Does that figure reconcile with the component values given, and what quantities are behind it?"),
            .init(id: "q3", text: "On what date was Amara Cherif extradited to the United States? Do the releases agree?"),
            .init(id: "q4", text: "How and when did Moazu Kromah come to be in U.S. custody? The releases use different words for it — are they describing the same event?"),
            .init(id: "q5", text: "How did the horns and ivory move, and how did the money come back to the enterprise?"),
            .init(id: "q6", text: "When did each defendant plead guilty, and what prison term did each receive?"),
            .init(id: "q7", text: "How old is Moazu Kromah according to the releases? Are the ages consistent?"),
            .init(id: "q8", text: "What restitution or forfeiture was ordered against Kromah at sentencing?"),
        ]),
        Case(id: "new8-ransom", title: "DOJ Criminal Division — Sodinokibi/REvil ransomware (Vasinskyi, Polyanin; the Kaseya attack)", files: folder(cid: "new8-ransom", in: new8Fixtures), questions: [
            .init(id: "q1", text: "Who was charged in November 2021, with what, and what maximum penalties did they face?"),
            .init(id: "q2", text: "Build the custody timeline for Vasinskyi: arrest, arrival in the United States, arraignment and sentence, with dates."),
            .init(id: "q3", text: "The sentencing release quotes the FBI Director on 'Vasinksyi'. Is that the same person as Yaroslav Vasinskyi?"),
            .init(id: "q4", text: "What is the $6.1 million mentioned in the releases — whose money, when was it taken, and do the 2021 and 2024 releases agree about it?"),
            .init(id: "q5", text: "How did the ransomware operation extract and move money?"),
            .init(id: "q6", text: "What was Vasinskyi's sentence, and what scale of offending did the Department attribute to him?"),
            .init(id: "q7", text: "Do the three releases agree on when the Kaseya attack happened and on Vasinskyi's nationality and age?"),
            .init(id: "q8", text: "Was Yevgeniy Polyanin ever arrested, extradited or sentenced?"),
        ]),
        Case(id: "new8-antiquities", title: "DOJ SDNY — Park Avenue art-gallery fraud (Ezra Chowaiki)", files: folder(cid: "new8-antiquities", in: new8Fixtures), questions: [
            .init(id: "q1", text: "Who was charged in December 2017, with what, and how did he come into custody?"),
            .init(id: "q2", text: "When was sentencing scheduled, and when did it actually happen?"),
            .init(id: "q3", text: "What did Chowaiki actually plead guilty to, compared with what he was first charged with?"),
            .init(id: "q4", text: "The releases give several money figures — $276,681, $11.8 million, $16 million and 'millions of dollars'. What is each, and do they contradict one another?"),
            .init(id: "q5", text: "How did the scheme work — where did the clients' money and artwork go?"),
            .init(id: "q6", text: "What was the sentence, and what financial orders came with it?"),
            .init(id: "q7", text: "The releases describe the defendant as 'of Brooklyn, New York' and later 'of New York, New York'. Is this the same person?"),
            .init(id: "q8", text: "What was the name of Chowaiki's gallery?"),
        ]),
        Case(id: "new8-campaign", title: "DOJ SDNY — foreign and straw campaign contributions (Parnas, Fruman, Correia, Kukushkin)", files: folder(cid: "new8-campaign", in: new8Fixtures), questions: [
            .init(id: "q1", text: "Who was charged in the Parnas case, with what, and what did the superseding indictment add?"),
            .init(id: "q2", text: "When and where were the defendants arrested?"),
            .init(id: "q3", text: "When was the trial scheduled, when was Parnas actually convicted, and when and to what was he sentenced?"),
            .init(id: "q4", text: "How did the foreign money reach the political campaigns, and do the 2019 and 2022 releases agree on the amount and the route?"),
            .init(id: "q5", text: "Who really paid the $325,000 contribution, how was it reported, and what did Parnas and Fruman tell the FEC about it?"),
            .init(id: "q6", text: "Are 'David Correia' and 'David Corriea' the same person, and is 'Foreign National-1' of the 2019 release the Andrey Muraviev of the 2022 release?"),
            .init(id: "q7", text: "What sentence did each defendant receive, and how does the Fraud Guarantee restitution compare with the loss described?"),
            .init(id: "q8", text: "When did Igor Fruman plead guilty, or was he convicted at trial?"),
        ]),
        Case(id: "new8-ppp", title: "DOJ ND Oklahoma — Paycheck Protection Program loan fraud (Ibanga Etuk, Teosha Etuk, Olusola Ojo)", files: folder(cid: "new8-ppp", in: new8Fixtures), questions: [
            .init(id: "q1", text: "Who were the defendants in the Tulsa/Owasso PPP case, and what was each convicted of?"),
            .init(id: "q2", text: "How much did the conspirators seek and how much did they actually obtain, do the releases agree, and do the restitution orders add up to the amount obtained?"),
            .init(id: "q3", text: "When was Ojo convicted, when was he scheduled to be sentenced, and when was he actually sentenced?"),
            .init(id: "q4", text: "How did the scheme work — which companies, which banks and which loan amounts are named for each defendant?"),
            .init(id: "q5", text: "Are 'Olusolo Ojo', 'Olusola Ojo' and 'Sam Ojo' the same person, and are 'Ab0veAll Business Inc' and 'AboveAll Business Inc' the same company?"),
            .init(id: "q6", text: "What sentence did each of the three receive, and who imposed them?"),
            .init(id: "q7", text: "The releases give different ages for the same people. Is that a contradiction?"),
            .init(id: "q8", text: "How much of the approximately $995,385 did each defendant personally receive, and which bank actually funded Ibanga Etuk's loan?"),
        ]),
        Case(id: "new8-safety", title: "DOJ Civil Division — Peanut Corporation of America salmonella outbreak (Parnell, Lightsey, Kilgore, Wilkerson)", files: folder(cid: "new8-safety", in: new8Fixtures), questions: [
            .init(id: "q1", text: "Who was charged in the Peanut Corporation of America case, when, and with what — and do the releases agree on the number of counts and the charging date?"),
            .init(id: "q2", text: "How large was the outbreak according to the releases, and do they agree?"),
            .init(id: "q3", text: "How did the defendants defraud PCA's customers, and how was the case proved at trial?"),
            .init(id: "q4", text: "What were the verdicts of 19 September 2014 for each defendant?"),
            .init(id: "q5", text: "What sentences did Stewart Parnell, Michael Parnell and Mary Wilkerson receive, and do '336 months' and '28 years' agree?"),
            .init(id: "q6", text: "When were Lightsey and Kilgore scheduled to be sentenced, when were they actually sentenced, and to what?"),
            .init(id: "q7", text: "Is 'Steward Parnell' the same person as Stewart Parnell, and are Stewart and Michael Parnell the same person?"),
            .init(id: "q8", text: "How much restitution were the defendants ordered to pay?"),
        ]),
    ]

    /// AI-50 fair run 9 (2026-11-28): six more US public cases from fields never used before (DOJ press releases, US
    /// Government works): an SDNY insider-trading ring (Lavidas / Nikas / Ariad), export-control evasion to Russia (Marchenko),
    /// H-1B visa fraud (Prasad, ED and ND Cal.), counterfeit airbags (Al-Abadi, WD Tenn.), a tech-support scam on elderly
    /// victims (Leyva / Ponmaran, SDNY) and an oxycodone prescriber (Ball, ED Va.). The last question of each case is one the
    /// documents do not answer. The answer keys are kept outside the repository.
    static let new9Fixtures = repoRoot.appendingPathComponent("KalsmritikoshTests/Fixtures/AgentEvalNew9", isDirectory: true)

    static let new9Cases: [Case] = [
        Case(id: "new9-insider", title: "SDNY — global insider trading ring: Telemaque Lavidas tips Georgios Nikas with Ariad inside information from his father (with Cohen, El-Khouri, Taylor, Windsor; later Malnik)", files: folder(cid: "new9-insider", in: new9Fixtures), questions: [
            .init(id: "q1", text: "What exactly was Telemaque Lavidas charged with in October 2019, count by count, and what was he convicted of in January 2020?"),
            .init(id: "q2", text: "On what dates were Bryan Cohen, Telemaque Lavidas and Joseph El-Khouri arrested, and where?"),
            .init(id: "q3", text: "When was Lavidas due to be sentenced, when was he actually sentenced, and what was the sentence?"),
            .init(id: "q4", text: "How much did Nikas make from the three Ariad tips, and does that square with the 'more than $15 million' the releases cite?"),
            .init(id: "q5", text: "How many times did inside information about Ariad pass from the father to Lavidas — do the October 2019 and the 2020 releases agree?"),
            .init(id: "q6", text: "One release calls Nikas Lavidas's 'best friend', another his 'close friend', and Lavidas is 38 in October 2019 but 39 in January 2020. Are these contradictions?"),
            .init(id: "q7", text: "Who is 'Director-1' in the October 2019 release, is 'George Nikas' someone else, and how did the information and the money flow in the Ariad scheme?"),
            .init(id: "q8", text: "Was Lavidas acquitted on any of the counts listed for him in the October 2019 chart?"),
        ]),
        Case(id: "new9-export", title: "SDNY / NSD — Maxim Marchenko, Hong Kong shell companies procuring military-grade OLED micro-displays for Russian end users", files: folder(cid: "new9-export", in: new9Fixtures), questions: [
            .init(id: "q1", text: "What was Maxim Marchenko charged with in September 2023, and what exactly did he plead guilty to?"),
            .init(id: "q2", text: "On what date was Marchenko first presented in court, and on what date did he plead guilty, and before whom?"),
            .init(id: "q3", text: "When was Marchenko scheduled to be sentenced, when was he actually sentenced, and to what?"),
            .init(id: "q4", text: "The releases say Marchenko's shell companies funneled more than $1.6 million to the United States, while a sentencing quote speaks of controlled technologies 'worth hundreds of thousands of dollars'. Do these money figures conflict?"),
            .init(id: "q5", text: "What false end-use did the network give the U.S. distributors, and does that story stay the same across the releases?"),
            .init(id: "q6", text: "One sentencing release says 'three years', the other '36 months'; Marchenko is 51 in two releases and 52 in two others; and some releases say 'night-vision googles'. Are any of these contradictions?"),
            .init(id: "q7", text: "Which companies did Marchenko use, is 'the Hong Kong shell entity' in the plea release one of them, and how did the scheme move the goods and the money?"),
            .init(id: "q8", text: "How much money was Marchenko ordered to forfeit or pay as a fine?"),
        ]),
        Case(id: "new9-visa", title: "EDCA / NDCA — Abhijit Prasad of Tracy, H-1B visa fraud with forged Cisco documents", files: folder(cid: "new9-visa", in: new9Fixtures), questions: [
            .init(id: "q1", text: "What was Abhijit Prasad charged with in December 2016, and what exactly was he convicted of?"),
            .init(id: "q2", text: "On what date did the grand jury return the indictment against Prasad?"),
            .init(id: "q3", text: "When was Prasad scheduled to be sentenced, when was he actually sentenced, and to what?"),
            .init(id: "q4", text: "How much was Prasad ordered to forfeit? The two sentencing releases give different figures — do they agree?"),
            .init(id: "q5", text: "How many false H-1B petitions did Prasad file — 31 or 19?"),
            .init(id: "q6", text: "The titles say 'over 30 counts', '21 counts of visa fraud' and 'Three Years' / '3 Years', the bodies 31 counts, 19 counts and 36 months; Prasad is 49 in 2016 and 52 in 2019. Are these contradictions?"),
            .init(id: "q7", text: "How did Prasad's scheme work, and whose identity was he charged with misusing?"),
            .init(id: "q8", text: "What was the name of Prasad's company, and how much did he charge the H-1B workers?"),
        ]),
        Case(id: "new9-counterfeit", title: "USAO WD Tennessee — Mohammed Al-Abadi, counterfeit motor vehicle airbags from China sold on eBay", files: folder(cid: "new9-counterfeit", in: new9Fixtures), questions: [
            .init(id: "q1", text: "What was Mohammed Al-Abadi charged with, what did he plead guilty to, and what was he sentenced for — exactly how many counts, and are the differently worded aircraft offences the same charge?"),
            .init(id: "q2", text: "On what date did Al-Abadi plead guilty, and on what date were the charges announced?"),
            .init(id: "q3", text: "When was Al-Abadi scheduled to be sentenced, and when was he actually sentenced and to what?"),
            .init(id: "q4", text: "What total maximum fine did Al-Abadi face according to the indictment release, and why does the plea release give only $2,000,000 — is that a contradiction?"),
            .init(id: "q5", text: "The plea release says Al-Abadi sold 'approximately 533' counterfeit airbags, the sentencing release 'more than 500'. Is that a contradiction? And do the releases agree on how many were recovered?"),
            .init(id: "q6", text: "Over what period did Al-Abadi run the scheme? Do the releases agree?"),
            .init(id: "q7", text: "How did the counterfeit-airbag scheme work, and how was it detected?"),
            .init(id: "q8", text: "How much money did Al-Abadi make from selling the counterfeit airbags, and was he ordered to pay a fine or restitution?"),
        ]),
        Case(id: "new9-elder", title: "USAO SDNY — $10 million tech-support fraud ring exploiting elderly victims (Romana Leyva, Vinoth Ponmaran; co-defendant Ariful Haque)", files: folder(cid: "new9-elder", in: new9Fixtures), questions: [
            .init(id: "q1", text: "Who was charged in the tech-support fraud case, and with or of which counts exactly? Did Vinoth Ponmaran's counts change?"),
            .init(id: "q2", text: "When and where was Ponmaran arrested, and when did he plead guilty?"),
            .init(id: "q3", text: "When were Leyva and Ponmaran scheduled to be sentenced, and when were they actually sentenced, to what?"),
            .init(id: "q4", text: "What forfeiture and restitution were Leyva and Haque ordered to pay, what do they total, and does Ponmaran's forfeiture fit the proceeds stated for his scheme?"),
            .init(id: "q5", text: "The 2021–2022 releases describe a $10 million fraud with 7,500 victims; the 2024 releases describe $6 million and 6,500 victims. Is that a real difference, and do the scheme periods match?"),
            .init(id: "q6", text: "Is 'LEVYA' in the January 2022 release a different person, and is 'over 6,000 victims' in the July 2024 quote a contradiction of '6,500'? Do the changing ages matter?"),
            .init(id: "q7", text: "How did the tech-support fraud work, and where did the victims' money go?"),
            .init(id: "q8", text: "Was Ponmaran ordered at sentencing to pay restitution, and how much money did the elderly victims get back?"),
        ]),
        Case(id: "new9-opioid", title: "USAO ED Virginia — Dr. Kirsten Van Steenberg Ball, Arlington home-practice physician, oxycodone distribution (office manager Candie/Candy Marie Calix)", files: folder(cid: "new9-opioid", in: new9Fixtures), questions: [
            .init(id: "q1", text: "What was Dr. Kirsten Ball charged with, and on how many counts was she convicted?"),
            .init(id: "q2", text: "Give the timeline: when was Ball indicted, convicted, scheduled to be sentenced and actually sentenced?"),
            .init(id: "q3", text: "Are 'Candie Marie Calix' and 'Candy Marie Calix' the same person, and what name did she use in the office?"),
            .init(id: "q4", text: "What financial penalties was Ball ordered to pay, what do they total, and where does the restitution go?"),
            .init(id: "q5", text: "How many oxycodone pills is Ball said to have distributed, and when did the Virginia Department of Health Professions investigate her? Do the releases agree?"),
            .init(id: "q6", text: "Ball's age is 68 in one release and 69 in two others, and the '360 pills per month' is described differently. Are these contradictions?"),
            .init(id: "q7", text: "How did the diversion scheme work and where did the pills end up?"),
            .init(id: "q8", text: "Was Ball convicted of causing the deaths of the three patients who died of overdoses?"),
        ]),
    ]

    /// The request log of one run (thread-safe: parts are read concurrently).
    nonisolated final class Exchange: @unchecked Sendable {
        private let lock = NSLock()
        private var current = "none"
        private var counters: [String: Int] = [:]
        private var sends: [String] = []
        private var prefixes: Set<String> = []
        private var currentText = ""
        private var problems: [String] = []
        /// The case's question texts (fair2: a picture request carrying any of them is a LEAK).
        let questionTexts: [String]
        init(questions: [String] = []) { questionTexts = questions }
        func set(_ q: String, text: String = "") { lock.withLock { current = q; currentText = text; sends = [] } }
        /// The asked question's text ("" for case-level reads).
        var questionText: String { lock.withLock { currentText } }
        /// fair2: filing checks (MISFILED, LEAK, UNPARSEABLE …) of the whole case run.
        func problem(_ s: String) { lock.withLock { problems.append(s) } }
        var issues: [String] { lock.withLock { problems } }
        /// X2: the distinct question prefixes of the case (target: one per case).
        func prefix(_ p: [String]) { lock.withLock { _ = prefixes.insert(CasePartReplyRepository.digest(p)) } }
        var distinctPrefixes: Int { lock.withLock { prefixes.count } }
        var question: String { lock.withLock { current } }
        var log: [String] { lock.withLock { sends } }
        func next(_ key: String) -> Int { lock.withLock { let n = counters[key, default: 0]; counters[key] = n + 1; return n } }
        func record(_ s: String) { lock.withLock { sends.append(s) } }
    }

    static func partNumber(_ prefix: [String]) -> Int {
        guard let first = prefix.first, let r = first.range(of: #"This is part (\d+) of"#, options: .regularExpression) else { return 1 }
        return Int(first[r].filter(\.isNumber).prefix(4)) ?? 1
    }

    static func reader(caseID: String, exchange: Exchange, layout: Layout = .classic) -> CaseReader {
        CaseReader { send in
            let kind: String
            let question: String?
            if send.purpose == "case.question" {
                kind = send.suffix.hasPrefix("Task: a check of an answer already given") ? "look" : "q"
                question = exchange.question
                exchange.prefix(send.prefix)
            } else if ["case.second", "case.textOnly", "case.decide"].contains(send.purpose) {
                // Owner decision 2026-11-30 — the second AI check's readings belong to their question (2026-12-12: also the
                // text-only reading of Highest Precision).
                kind = send.purpose.replacingOccurrences(of: "case.", with: "")
                question = exchange.question
            } else {
                kind = send.purpose.replacingOccurrences(of: "case.", with: "")
                question = nil
            }
            let part = partNumber(send.prefix)
            let round = exchange.next("\(caseID)/\(question ?? "_\(kind)")|\(kind)|\(part)")
            let base = layout.request(caseID, question: question, kind: kind, part: part, round: round)
            let step = base.components(separatedBy: "/").last ?? base
            // fair2: the request names itself on its first line (case, step, question number or "picture").
            let index = question.map { $0.hasPrefix("q") ? String($0.dropFirst()) : $0 } ?? kind
            var dump = layout.isFair ? "CASE=\(caseID) STEP=\(step) QUESTION_INDEX=\(index)\n" : ""
            dump += "=== REQUEST \(base) purpose=\(send.purpose) batch=\(send.batch) replyTokens=\(send.replyTokens)\n"
            for (i, b) in send.prefix.enumerated() { dump += "\n--- PREFIX BLOCK \(i + 1) of \(send.prefix.count) ---\n" + b + "\n" }
            dump += "\n--- SUFFIX ---\n" + send.suffix + "\n"
            write(dump, base + ".txt", layout)
            let reply = read(base + ".reply.json", layout)
            if layout.isFair {
                checkFiling(caseID: caseID, step: step, kind: kind, question: question, asked: exchange.questionText,
                            request: dump, reply: reply, exchange: exchange)
            }
            exchange.record("\(base) reply=\(reply == nil ? "placeholder" : "file") tokens≈\(CaseReader.estimatedTokens(send.prefix + [send.suffix]))")
            return CaseReader.Reply(text: reply ?? placeholder)
        }
    }

    /// fair2 filing checks, impossible to miss (console lines `AGENTEVAL|MISFILED|…`, `AGENTEVAL|LEAK|…`, and
    /// run/<case>/filing-checks.txt). They only report: a misfiled reply still flows through the app unchanged, as a real
    /// misanswer would.
    static func checkFiling(caseID: String, step: String, kind: String, question: String?, asked: String,
                            request: String, reply: String?, exchange: Exchange) {
        func flag(_ label: String, _ detail: String) {
            let line = "\(label)|\(caseID)|\(step)|\(detail)"
            exchange.problem(line)
            print("AGENTEVAL|\(line)")
        }
        // No question text may appear in a case-level request (the picture above all).
        if question == nil {
            for (i, q) in exchange.questionTexts.enumerated() where request.contains(q) {
                flag(kind == "picture" ? "LEAK" : "QUESTION-TEXT-IN-CASE-LEVEL", "q\(i + 1) text appears in this \(kind) request")
            }
        }
        guard let reply else { return }
        guard let data = reply.data(using: .utf8),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            flag("UNPARSEABLE", "the reply file is not a JSON object")
            return
        }
        guard question != nil else { return }
        let said = (json["answers_question"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !said.isEmpty {
            if !VerifiedAnswerComposer.sameQuestion(said, asked) {
                let other = exchange.questionTexts.firstIndex { VerifiedAnswerComposer.sameQuestion(said, $0) }.map { "q\($0 + 1)" } ?? "no question of this case"
                flag("MISFILED", "asked \(question ?? "?"): \u{201C}\(asked)\u{201D} — reply answers \(other): \u{201C}\(said.prefix(200))\u{201D}")
            }
        } else if kind == "q", let status = json["status"] as? String, ["answered", "not_stated"].contains(status) {
            flag("MISFILED", "asked \(question ?? "?"): \u{201C}\(asked)\u{201D} — final reply (status \(status)) carries no answers_question")
        }
    }

    static func describe(_ a: VerifiedAnswer, path: InvestigationAnswerService.CaseReadPath?, seconds: Double) -> String {
        var s = "path=\(path.map(\.rawValue) ?? "nil") intentKind=\(a.intentKind ?? "nil") state=\(String(describing: a.answerState)) refused=\(a.refused) writer=\(VerifiedAnswerComposer.writer(of: a)) seconds=\(String(format: "%.2f", seconds))\n"
        s += "--- BODY ---\n\(a.body)\n"
        if !a.citations.isEmpty {
            s += "--- CITATIONS ---\n" + a.citations.map { "- \($0.objectID.uuidString.prefix(8)): \($0.snippet.prefix(300))" }.joined(separator: "\n") + "\n"
        }
        return s
    }
}

@Suite("Agent eval — real solved cases with the agent as the AI reader", .serialized, .enabled(if: AgentEval.isOn))
struct AgentReaderEvalTests {

    @Test("Work every selected case through the one case path, dumping each AI request and reading the agent's replies")
    func run() async throws {
        let awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Agent eval run")
        defer { ProcessInfo.processInfo.endActivity(awake) }
        let selected = AgentEval.selected
        // AI-50 fair run 9: the 10 real cases, the 6 real3, the 6 real4, the 6 intl5, the 6 mix6, the 6 us7, the 6 new8 and the
        // 6 new new9 public cases, fair9 layout and flow (picture first, then questions).
        print("AGENTEVAL|start|root=\(AgentEval.fair11Root.path)|replies=\(AgentEval.fair11Replies.path)|cases=\(selected.isEmpty ? "all" : selected.sorted().joined(separator: ","))")
        let summary: [String] = try await AgentEval.serially {
            var lines: [String] = []
            for c in AgentEval.cases + AgentEval.real3Cases + AgentEval.real4Cases + AgentEval.intl5Cases + AgentEval.mix6Cases + AgentEval.us7Cases + AgentEval.new8Cases + AgentEval.new9Cases where selected.isEmpty || selected.contains(c.id) {
                lines.append(contentsOf: try await Self.work(c, layout: .fair11))
            }
            return lines
        }
        AgentEval.write(summary.joined(separator: "\n") + "\n", "run/summary-real-\(selected.isEmpty ? "all" : selected.sorted().joined(separator: "_")).txt", .fair11)
        print("AGENTEVAL|done|\(summary.count) line(s)")
    }

    /// Why the verifier kept or dropped each claim of the agent's last question reply and second-look reply (diagnostic:
    /// the same `VerifiedAnswerComposer.verify` the case path runs, over the same case documents and question).
    static func verifierReasons(caseID: String, q: AgentEval.Question, documents: [CaseReader.Document], layout: AgentEval.Layout = .classic) -> String {
        var out = "--- VERIFIER (per claim of the agent's replies) ---\n"
        let passages = CaseReader.passages(documents)
        let person = ProceedingAnswerer.person(in: q.text)
        out += "question person: \(person ?? "none")\n"
        for kind in ["q", "look"] {
            var last: String?
            for round in 0..<10 {
                if let r = AgentEval.read(layout.request(caseID, question: q.id, kind: kind, part: 1, round: round) + ".reply.json", layout) { last = r }
            }
            guard let reply = last, let parsed = VerifiedAnswerComposer.parse(reply) else { continue }
            // Accuracy F1/F5 (2026-11-25): the verifier checks in rounds (same-document quotes and identifiers in verified
            // quotes count from the second round), so the per-claim reasons come from `verify`, not a lone `whyNot`.
            var dropped = VerifiedAnswerComposer.verify(parsed, passages: passages, question: q.text, person: person).droppedClaims
            for claim in parsed.claims ?? [] {
                let text = claim.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                var why: String?
                if let i = dropped.firstIndex(where: { $0.text == text && $0.passage == claim.passage }) { why = dropped[i].reason; dropped.remove(at: i) }
                else if text.isEmpty { why = VerifiedAnswerComposer.whyNot(claim, passages: passages, person: person) }
                out += "\(kind): \(why.map { "DROPPED (\($0))" } ?? "kept") — \(claim.text ?? "")\n"
            }
        }
        return out
    }

    /// fair3: what the app did with the reply, read from the shown answer — the AI's conclusion shown or withheld (and why),
    /// a relevance warning (the reply was not for this question), stopped-early reasons, statements dropped by the verifier.
    static func notes(_ a: VerifiedAnswer) -> String {
        var out = "--- NOTES ---\n"
        let body = a.body
        if body.contains(VerifiedAnswerComposer.conclusionLabel) {
            out += "conclusion: shown\n"
        } else if let r = body.range(of: "(Check before relying on it: ") {
            out += "conclusion: SHOWN NOT FULLY CHECKED — \(body[r.upperBound...].prefix(while: { $0 != "\n" }).prefix(200))\n"
        } else if let r = body.range(of: "(The AI's conclusion is not shown: ") {
            let rest = body[r.upperBound...]
            out += "conclusion: WITHHELD — \(rest.prefix(while: { $0 != "\n" }).dropLast(2))\n"
        } else {
            out += "conclusion: none in the shown answer\n"
        }
        out += "relevance: \(body.contains(VerifiedAnswerComposer.relatedEvidenceLabel) ? "WARNING — the reply was not for this question" : "no warning")\n"
        out += "stopped early: \(CaseReader.stoppedEarlyReasons(body) ?? "no")\n"
        if let r = body.range(of: #"\d+ statements? the AI proposed did not check out"#, options: .regularExpression) {
            out += "verifier: \(body[r])\n"
        } else {
            out += "verifier: nothing dropped\n"
        }
        out += "refused=\(a.refused) confidence=\(a.confidence)\n"
        return out
    }

    static func work(_ c: AgentEval.Case, layout: AgentEval.Layout = .classic) async throws -> [String] {
        func write(_ text: String, _ name: String) { AgentEval.write(text, layout.output(c.id, name), layout) }
        var out: [String] = []
        func note(_ s: String) { out.append("\(c.id)|\(s)"); print("AGENTEVAL|\(c.id)|\(s.replacingOccurrences(of: "\n", with: " ⏎ ").prefix(600))") }
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("aee-\(UUID().uuidString)", isDirectory: true)
        let folder = temp.appendingPathComponent("documents", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }

        // 1. Boot the app on a throwaway ledger; import the case's documents through the real pipeline.
        let t0 = Date()
        let state = await AppState(bookmarks: BookmarkStore(ephemeral: true))
        await state.boot(databaseURL: temp.appendingPathComponent("ledger.sqlite"))
        note("boot|\(String(format: "%.2f", Date().timeIntervalSince(t0)))s")
        let ingest = try #require(await state.ingest)
        let db = try #require(await state.database)
        let coordinator = try #require(await state.workspaceSourceCoordinator)
        let cases = try #require(await state.investigationCases)
        let intake = try #require(await state.investigationWorkspaceIntake)
        let answers = try #require(await state.investigationAnswers)
        var fileIDs: [UUID] = []
        let t1 = Date()
        for (name, bytes) in try c.files() {
            let url = folder.appendingPathComponent(name)
            try bytes.write(to: url)
            let s = Date()
            do {
                let r = try await ingest.ingest(fileAt: url)
                fileIDs.append(r.fileRecord.id)
                note("ingest|\(name)|chunks=\(r.chunkCount) entities=\(r.entityCount) events=\(r.eventCount) status=\(r.processingStatus.map { "\($0)" } ?? "nil") outcome=\(r.intakeOutcome.map { $0.rawValue } ?? "nil") \(String(format: "%.2f", Date().timeIntervalSince(s)))s")
            } catch {
                note("ingest|\(name)|ERROR \(error)")
            }
        }
        await ingest.drainEmbeddingsNow()
        note("ingest-total|\(String(format: "%.2f", Date().timeIntervalSince(t1)))s")

        // 2. A case over the imported documents.
        let t2 = Date()
        let ws = UUID(), now = Date()
        try await db.exec("INSERT INTO workspaces (id, title, created_at, updated_at) VALUES (?,?,?,?);",
                          [.uuid(ws), .text(c.title), .real(now.timeIntervalSince1970), .real(now.timeIntervalSince1970)])
        try await coordinator.addSources(Set(fileIDs), to: ws, at: now)
        let record = try await cases.createCase(workspaceID: ws, title: c.title, actor: "Agent Investigator", at: now)
        let (_, included) = try await intake.includeWorkspaceSources(caseID: record.id, actor: "Agent Investigator", at: now)
        note("case|\(included) document(s) included|\(String(format: "%.2f", Date().timeIntervalSince(t2)))s")
        let access = SensitiveAccessContext(scope: SensitiveScope(workspaceID: ws, maximumSensitivity: .restricted, permitsPrivilegedMaterial: false, purpose: .export))

        // 3. What the permission sheet would show and the briefing the reader gets (the app's own plan).
        var caseDocuments: [CaseReader.Document] = []
        if let objects = await state.objects, let scopes = await state.sensitiveScopes {
            let plan = await state.caseWholeReading(objects: objects, sensitiveScopes: scopes)
            let ctx = try await answers.scopeContext(caseID: record.id)
            let (prepared, excluded) = await plan.prepare(caseID: record.id, versions: ctx.scope.authorizedSourceVersionIDs, binding: answers.cloudScope(caseID: record.id))
            let notReadable = await plan.notReadable(record.id)
            var consent = "case=\(c.title)\nauthorised source versions=\(ctx.scope.authorizedSourceVersionIDs.count)\n"
            if let p = prepared {
                caseDocuments = p.documents
                consent += "documents sent=\(p.documents.count) of \(p.caseDocuments) case documents; parts=\(p.parts.count); tokens≈\(p.tokens); limit=\(p.limit); readsWhole=\(p.fits)\n"
                consent += p.documents.enumerated().map { "  [Document \($0 + 1)] \($1.fileName ?? "?") \($1.text.utf8.count) bytes" }.joined(separator: "\n") + "\n"
                write(p.briefing.isEmpty ? "(no briefing)" : p.briefing, "briefing.txt")
                note("briefing|\(p.briefing.count) chars, \(p.briefing.split(separator: "\n").filter { $0.hasPrefix("- ") }.count) lines")
            } else {
                consent += "NOTHING SENDABLE\n"
            }
            consent += "excluded=\(excluded.map { "\($0.name): \($0.reason ?? "?")" })\nnot readable=\(notReadable.map { "\($0.name): \($0.reason ?? "?")" })\n"
            write(consent, "consent.txt")
        }

        // 4. The case tools without AI: the rules contradiction check and the drafted timeline.
        try await PrivacyGate.TestOverride.$offlineNoLLM.withValue(true) {
            let gap = try #require(await state.investigationContradictionGap)
            let t = Date()
            let run = try await gap.findContradictions(caseID: record.id)
            var text = "documents=\(run.documents) rule findings=\(run.ruleFindings.count) (\(String(format: "%.2f", Date().timeIntervalSince(t)))s)\n"
            text += run.ruleFindings.map { "- \($0.kind) · \($0.subject) · \($0.attribute): “\($0.valueA)” vs “\($0.valueB)”" }.joined(separator: "\n")
            let t3 = Date()
            let drafts = try await gap.buildDrafts(caseID: record.id, useAI: false)
            text += "\n\n=== drafted timeline (rules) \(drafts.timeline.count) item(s), \(String(format: "%.2f", Date().timeIntervalSince(t3)))s ===\n"
            text += drafts.timeline.map { "- \($0.year)-\(String(format: "%02d", $0.month))-\(String(format: "%02d", $0.day)) — \($0.what)" }.joined(separator: "\n")
            write(text, "case-tools.txt")
            note("case-tools|contradictions=\(run.ruleFindings.count) timeline=\(drafts.timeline.count)")
        }

        // 4b. AI-50 (hard layout): the case picture is built FIRST, before any question exists in the run — the same
        // `ensurePicture` the first AI question of a case waits for (InvestigationAnswerService), under the case permission
        // answered "Allow". While any picture step was answered by a placeholder (no reply file yet), no question is asked,
        // so no question request is dumped against an unfinished picture; the reader answers the picture steps and re-runs.
        let exchange = AgentEval.Exchange(questions: c.questions.map(\.text))
        var held = false
        if layout != .classic {
            var readers = CloudReaders(modelsAllowedOverride: true)
            readers.caseReader = AgentEval.reader(caseID: c.id, exchange: exchange, layout: layout)
            await state.cloudReaderHolder.set(readers)
            await MainActor.run { CaseReadConsent.shared.scriptedAnswer = true }   // the case permission: Allow, given programmatically
            exchange.set("_picture")
            if let objects = await state.objects, let scopes = await state.sensitiveScopes {
                let plan = await state.caseWholeReading(objects: objects, sensitiveScopes: scopes)
                let ctx = try await answers.scopeContext(caseID: record.id)
                if let prepared = await plan.prepare(caseID: record.id, versions: ctx.scope.authorizedSourceVersionIDs,
                                                     binding: answers.cloudScope(caseID: record.id)).prepared,
                   let reader = await plan.reader(),
                   await plan.permitted(caseID: record.id, prepared: prepared, question: "") {
                    let tp = Date()
                    let stored = await plan.ensurePicture(reader, prepared, caseID: record.id)
                    note("picture-first|\(stored) record(s) stored|parts=\(prepared.parts.count)|\(String(format: "%.2f", Date().timeIntervalSince(tp)))s")
                } else {
                    note("picture-first|NOT RUN (nothing sendable, no reader or no permission)")
                }
            }
            let steps = exchange.log
            let pending = steps.filter { $0.contains("reply=placeholder") }
            write("picture steps this run:\n" + steps.joined(separator: "\n") + "\n", "picture-steps.txt")
            if !pending.isEmpty, !AgentEval.forceQuestions {
                held = true
                note("questions-held|\(pending.count) picture step(s) still without a reply: \(pending.map { $0.components(separatedBy: " ").first ?? $0 }.joined(separator: ", "))")
            } else {
                note("picture-complete|\(steps.count) picture step(s), all answered — asking the questions")
            }
        }

        // 5. Each question: the rules (AI-off) reading, then the AI path with the agent as the reader.
        for q in c.questions where !held {
            await state.cloudReaderHolder.set(CloudReaders())
            let tr = Date()
            let rules = try await PrivacyGate.TestOverride.$offlineNoLLM.withValue(true) {
                try await answers.answer(caseID: record.id, question: q.text, access: access).verified
            }
            let rulesSeconds = Date().timeIntervalSince(tr)
            write("Q: \(q.text)\n" + AgentEval.describe(rules, path: await answers.lastCasePath, seconds: rulesSeconds), "\(q.id)/rules.txt")

            var readers = CloudReaders(modelsAllowedOverride: true)
            readers.caseReader = AgentEval.reader(caseID: c.id, exchange: exchange, layout: layout)
            await state.cloudReaderHolder.set(readers)
            await MainActor.run { CaseReadConsent.shared.scriptedAnswer = true }   // the case permission: Allow, given programmatically
            exchange.set(q.id, text: q.text)
            let ta = Date()
            let final = try await PrecisionChecks.$override.withValue(AgentEval.precisionLevel) {
                try await SecondLookPolicy.$override.withValue(AgentEval.lookPolicy) {
                    try await answers.answer(caseID: record.id, question: q.text, access: access).verified
                }
            }
            // Owner decision 2026-11-30 — the second AI check runs after the answer; the harness waits for it (the app does not).
            await answers.waitForBackgroundWork(caseID: record.id)
            let seconds = Date().timeIntervalSince(ta)
            let path = await answers.lastCasePath
            var text = "Q: \(q.text)\n" + AgentEval.describe(final, path: path, seconds: seconds)
            if let id = final.ledgerAnswerID, let check = await MainActor.run(body: { AnswerCheckCenter.shared.status(answerID: id) }) {
                text += AgentEval.describeCheck(check)
            }
            text += "--- SENDS ---\n" + exchange.log.joined(separator: "\n") + "\n"
            text += Self.verifierReasons(caseID: c.id, q: q, documents: caseDocuments, layout: layout)
            if layout.hasRunNotes { text += Self.notes(final) }
            write(text, "\(q.id)/final.txt")
            note("\(q.id)|path=\(path.map(\.rawValue) ?? "nil")|kind=\(final.intentKind ?? "nil")|sends=\(exchange.log.count)|rules \(String(format: "%.2f", rulesSeconds))s ai \(String(format: "%.2f", seconds))s|\(final.body.prefix(240))")
        }
        note("prefixes|\(exchange.distinctPrefixes) distinct question prefix(es) for \(c.questions.count) question(s)")
        if layout.isFair {
            let issues = exchange.issues
            write(issues.isEmpty ? "no filing problems\n" : issues.joined(separator: "\n") + "\n", "filing-checks.txt")
            note("filing|\(issues.filter { $0.hasPrefix("MISFILED") }.count) MISFILED, \(issues.filter { $0.hasPrefix("LEAK") }.count) LEAK, \(issues.count) issue(s) in all")
        }
        if let db = await state.database {
            let records = (try? await CaseAIRecordRepository(database: db).records(caseID: record.id)) ?? []
            write(records.map { "- [\($0.kind.rawValue)/\($0.origin)\(layout.hasRunNotes ? " run=" + ($0.runID.map { String($0.uuidString.prefix(8)) } ?? "none") : "")] \($0.dateText.map { $0 + ": " } ?? "")\($0.text)\($0.entityType.map { " — " + $0 } ?? "")\($0.role.map { "; " + $0 } ?? "")" }.joined(separator: "\n"),
                            "picture-records.txt")
            note("picture|\(records.filter { $0.origin == "picture" }.count) record(s) from the picture, \(records.filter { $0.origin == "question" }.count) from questions")
            if layout.hasRunNotes {
                // ALCOA ALC-02 provenance: every AI run the case recorded (kind, provider, model asked / served, requester, state).
                let runs = (try? await CaseAIRecordRepository(database: db).runs(caseID: record.id)) ?? []
                write(runs.map { "- \($0.id.uuidString.prefix(8)) kind=\($0.kind) provider=\($0.provider) model=\($0.modelRequested) served=\($0.modelServed ?? "not recorded")\($0.fallback ? " (FALLBACK)" : "") by=\($0.requestedBy) state=\($0.state)" }.joined(separator: "\n") + "\n",
                      "ai-runs.txt")
                let unattributed = records.filter { $0.runID == nil }.count
                note("provenance|\(runs.count) AI run(s): \(Dictionary(grouping: runs, by: \.kind).map { "\($0.key)=\($0.value.count)" }.sorted().joined(separator: " ")); states \(Set(runs.map(\.state)).sorted().joined(separator: ",")); \(unattributed) record(s) without a run id")
            }
            // The briefing as the questions saw it (after the picture).
            if let objects = await state.objects, let scopes = await state.sensitiveScopes {
                let plan = await state.caseWholeReading(objects: objects, sensitiveScopes: scopes)
                let ctx = try await answers.scopeContext(caseID: record.id)
                if let p = await plan.prepare(caseID: record.id, versions: ctx.scope.authorizedSourceVersionIDs, binding: answers.cloudScope(caseID: record.id)).prepared {
                    write(p.briefing, "briefing-after-picture.txt")
                }
            }
        }
        await state.cloudReaderHolder.set(CloudReaders())
        await MainActor.run { CaseReadConsent.shared.scriptedAnswer = nil }
        // The background AI-suggestions read (AI-37) may still be running; give it a moment, then close.
        try? await Task.sleep(for: .seconds(1))
        await state.shutdown()
        return out
    }
}

/// AI-50 (2026-11-24) — the hard multi-document set for a FAIR reader. Same case path as above; the dumps are laid out
/// as requests/<case>/<step>.txt (the only files the reader opens) and run/<case>/… (questions' rules readings, final
/// answers, briefings). The case picture is built before any question, and no question is asked while a picture step
/// still lacks its reply, so the reader meets each question only inside its own question request.
@Suite("Agent eval — hard multi-document cases, fair reader layout", .serialized, .enabled(if: AgentEval.hardOn))
struct AgentReaderHardEvalTests {

    @Test("Work every selected hard case: picture first, then the questions, dumping each AI request for the reader")
    func run() async throws {
        // Fix (AI-50, 2026-11-24): run 1's two 15-minute silences were the Mac's idle Maintenance Sleep (pmset log:
        // 05:25:29 and 05:40:53, 900 s each) freezing the process mid-question — not an app hang. Keep the Mac awake.
        let awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Agent eval run")
        defer { ProcessInfo.processInfo.endActivity(awake) }
        let selected = AgentEval.hardSelected
        print("AGENTEVAL|hard-start|root=\(AgentEval.fair11Root.path)|replies=\(AgentEval.fair11Replies.path)|cases=\(selected.isEmpty ? "all" : selected.sorted().joined(separator: ","))")
        // AI-50 fair re-run: the two controls (forensic, individual) are run by AgentReaderEvalTests on the same flow and
        // into the same requests/<case>/ folders, so they are not run twice here.
        let realIDs = Set(AgentEval.cases.map(\.id))
        let summary: [String] = try await AgentEval.serially {
            var lines: [String] = []
            for c in AgentEval.hardCases where (selected.isEmpty || selected.contains(c.id)) && !realIDs.contains(c.id) {
                lines.append(contentsOf: try await AgentReaderEvalTests.work(c, layout: .fair11))
            }
            return lines
        }
        AgentEval.write(summary.joined(separator: "\n") + "\n", "run/summary-hard-\(selected.isEmpty ? "all" : selected.sorted().joined(separator: "_")).txt", .fair11)
        print("AGENTEVAL|hard-done|\(summary.count) line(s)")
    }
}
#endif
