//
//  EvidenceVerifier.swift
//  Kalsmritikosh
//
//  Last gate before any answer ships. Delegates confidence + contradiction
//  scoring to ConfidenceEngine and uses the report to decide whether to
//  ship, refuse, or downgrade. Without citations, no answer.
//

import Foundation
import OSLog

/// Task #30 verify+fallback sub-profiler (env-gated KALSMRITIKOSH_VERIFY_CLOCK,
/// inert in production). Sub-signposts inside verify() that SUM to the stage
/// the top-level StageClock measures — so the 47 s of the flagship's answer
/// (retrieve1 collapsed to ~0.2 s; verify+fallback IS the cost now) gets a
/// per-question breakdown with the cross-encoder candidate count for the
/// magnitude-model reconciliation (count × unit-B's ~0.86 s/call).
nonisolated final class VerifyClock: @unchecked Sendable {
    nonisolated static let enabled = ProcessInfo.processInfo.environment["KALSMRITIKOSH_VERIFY_CLOCK"] == "1"
    private let t0 = Date()
    private var last = Date()
    private var rows: [(String, Double)] = []
    var rerankCandidates = 0
    func mark(_ s: String) {
        guard Self.enabled else { return }
        let now = Date(); rows.append((s, now.timeIntervalSince(last))); last = now
    }
    func dump(_ q: String) {
        guard Self.enabled else { return }
        let tbl = rows.map { "\($0.0)=\(String(format: "%.2f", $0.1))s" }.joined(separator: " ")
        print("VERIFYCLOCK q=\"\(q.prefix(28))\" \(tbl) rerankCands=\(rerankCandidates) total=\(String(format: "%.2f", Date().timeIntervalSince(t0)))s")
    }
}

public struct EvidenceVerifier: Verifier {
    /// Per-claim citation cap (Item 1 of UPDATE_08). The previous
    /// `claims.flatMap { ... supportingObjectIDs.map { ... } }` emitted
    /// one citation per (claim × supportingObject) pair with no dedupe
    /// and no ranking — so a 16-claim answer with 4 supporting objects
    /// per claim shipped 64 raw citations, drowning the real source in
    /// noise (Gate 1: lookup precision 0.02). The cap is per-claim and
    /// NOT global so aggregation answers can still cite many sources.
    public static let maxCitationsPerClaim = 3

    /// Unit-A binding #3 — TIME is an input to freshness-aware confidence,
    /// so harness runs treat it like one. Production uses the real clock
    /// (freshness decay is correct product behavior, untouched). When
    /// KALSMRITIKOSH_REFERENCE_NOW is set (epoch seconds; test runs pass it
    /// via the TEST_RUNNER_ prefix), that instant is the answer path's
    /// "now", making sealed artifacts byte-comparable across days — the
    /// zero-epsilon seal. Never set in the shipped app.
    /// Do the passages show a value of the requested field's kind — a written date for a date
    /// field, a number after "No." for an identifier, an amount for money, the label's own noun
    /// for a text field ("court")?
    nonisolated static func passagesMayCarry(field: String, label: String, texts: [String]) -> Bool {
        let joined = texts.joined(separator: "\n")
        guard !joined.isEmpty else { return false }
        func has(_ pattern: String) -> Bool {
            joined.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
        }
        switch FactSchemaRegistry.expectedShape(of: field) {
        case .date:
            return has(#"\b(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\.?\s+\d{1,2},?\s+\d{4}\b"#)
                || has(#"\b\d{4}-\d{2}-\d{2}\b|\b\d{1,2}/\d{1,2}/\d{4}\b"#)
        case .identifier:
            // A number after "No." is any document's reference; it answers only the identifier the
            // label names — the label's own word must be in the passages too ("trademark number"
            // asked of a patent letter is still absent). A case or docket number is the "No." of
            // a caption.
            let qualifier = label.lowercased().split(separator: " ").first.map(String.init) ?? ""
            guard has(#"\b(?:no|nos|number|#)\.?\s*[a-z]{0,5}[-:]?\d[\d\-:a-z]{1,}"#) else { return false }
            if ["case", "docket"].contains(qualifier) { return true }
            return qualifier.count >= 4 && has("\\b" + NSRegularExpression.escapedPattern(for: qualifier) + "\\b")
        case .money:
            return has(#"[$€£₹]\s?\d"#)
        default:
            let noun = label.lowercased().split(separator: " ").last.map(String.init) ?? ""
            return noun.count >= 4 && has("\\b" + NSRegularExpression.escapedPattern(for: noun) + "\\b")
        }
    }

    nonisolated static func referenceNow() -> Date {
        guard let raw = ProcessInfo.processInfo.environment["KALSMRITIKOSH_REFERENCE_NOW"],
              let secs = TimeInterval(raw) else { return Date() }
        return Date(timeIntervalSince1970: secs)
    }

    /// UPDATE_14 — intent-aware global cap on distinct doc citations.
    /// After the per-claim cap + cross-claim dedupe, the survivor list
    /// still ran 6–8 docs deep because 5+ experts each contributed top
    /// chunks. Lookup answers should cite 1–3 docs; reconstruction and
    /// aggregation legitimately need more. These caps are intent-keyed,
    /// with an aggregation-shape override for question text that asks
    /// for breadth ("all", "total", "how many", "list", …).
    public static let lookupCitationCap = 3
    public static let reconstructCitationCap = 6
    public static let executiveCitationCap = 8
    public static let aggregationCitationCap = 8

    /// Question-shape hints that always get the generous cap even if
    /// the intent detector classified the question as factualLookup.
    /// Without this guard a "How many emails reference Supplier ABC?"
    /// question would lose recall on aggregation-class questions.
    private static let aggregationShapeKeywords: [String] = [
        "all ", " total", "how many", "how much", "count of",
        "each ", "list ", "list all", "sum of", "summarize all",
        "across the", "across all"
    ]

    /// Question text matches an aggregation shape ("all X", "how many",
    /// "list all", "across the…"). Drives both the generous global
    /// citation cap AND the G2-1.5 reranker bypass — aggregation needs
    /// breadth of coverage, but the reranker scores relevance, so it
    /// systematically drops the long tail of legitimate evidence.
    private static func isAggregationShape(_ intent: UserIntent) -> Bool {
        let q = " " + intent.rawQuestion.lowercased() + " "
        return aggregationShapeKeywords.contains(where: { q.contains($0) })
    }

    /// G2-MMR — Maximal Marginal Relevance lambda. 0.7 = 70% weight on
    /// relevance, 30% on diversity. chatmind-pipeline's validated value.
    /// Lower → more diversity / less relevance pull; higher → vice-versa.
    private static let mmrLambda = 0.7

    /// MMR pass over reranked citation survivors.
    ///
    /// Greedy selection: at each step, pick the candidate that
    /// maximizes  λ * relevance − (1 − λ) * maxSimilarityToAlreadyPicked.
    /// Relevance combines reranker + retrieval scores. Similarity is
    /// token-Jaccard on snippets — cheap, deterministic, no embedder
    /// needed. Stops when `limit` citations are picked.
    ///
    /// Fixes the aggregation pile-up pattern (UPDATE_18 §2): without
    /// MMR, a thread of 4 near-identical supplier emails monopolizes
    /// the citation cap and crowds out the contract/amendment that
    /// completes the answer.
    private static func applyMMR(
        citations: [VerifiedAnswer.Citation],
        rerankByObject: [KnowledgeObject.ID: Double],
        scoreByObject: [KnowledgeObject.ID: Double],
        lambda: Double,
        limit: Int
    ) -> [VerifiedAnswer.Citation] {
        guard citations.count > limit else { return citations }

        // Pre-tokenize each snippet once. Short tokens (<3 chars) are
        // dropped to suppress stop-word noise; lowercasing makes the
        // Jaccard case-insensitive.
        let tokensByID: [KnowledgeObject.ID: Set<String>] = Dictionary(
            citations.map { c in
                let toks = c.snippet
                    .lowercased()
                    .components(separatedBy: CharacterSet.alphanumerics.inverted)
                    .filter { $0.count >= 3 }
                return (c.objectID, Set(toks))
            },
            // Two citations into one document (two passages) share its tokens.
            uniquingKeysWith: { $0.union($1) }
        )

        func relevance(_ c: VerifiedAnswer.Citation) -> Double {
            let r = rerankByObject[c.objectID] ?? 0.5
            let s = scoreByObject[c.objectID] ?? 0.5
            return (r + s) / 2
        }

        func jaccard(_ a: Set<String>, _ b: Set<String>) -> Double {
            if a.isEmpty && b.isEmpty { return 0 }
            let inter = a.intersection(b).count
            let union = a.union(b).count
            return union == 0 ? 0 : Double(inter) / Double(union)
        }

        var pool = citations
        var picked: [VerifiedAnswer.Citation] = []
        picked.reserveCapacity(limit)

        while !pool.isEmpty && picked.count < limit {
            var bestIdx = 0
            var bestScore = -Double.infinity
            for (i, c) in pool.enumerated() {
                let rel = relevance(c)
                let cToks = tokensByID[c.objectID] ?? []
                var maxSim = 0.0
                for p in picked {
                    let sim = jaccard(cToks, tokensByID[p.objectID] ?? [])
                    if sim > maxSim { maxSim = sim }
                }
                let score = lambda * rel - (1 - lambda) * maxSim
                if score > bestScore {
                    bestScore = score
                    bestIdx = i
                }
            }
            picked.append(pool.remove(at: bestIdx))
        }
        return picked
    }

    /// Choose the per-answer global cap by intent kind + question shape.
    private static func intentCitationCap(_ intent: UserIntent) -> Int {
        if isAggregationShape(intent) {
            return aggregationCitationCap
        }
        switch intent.kind {
        case .factualLookup, .semanticSearch, .unknown:
            return lookupCitationCap
        case .reconstructTimeline, .reconstructProject, .reconstructRelationship:
            return reconstructCitationCap
        case .executiveBriefing, .riskDetection, .missingInformation:
            return executiveCitationCap
        }
    }

    public let minimumConfidence: Confidence
    public let minimumCitations: Int
    /// Answerability gate (inspired by chatmind-pipeline's ANSWERABILITY_MIN_SCORE).
    /// When the BEST retrieval score across all chunks is below this floor,
    /// the verifier refuses before running the LLM reranker — saves wasted
    /// latency AND prevents weak evidence from producing a confidently-
    /// worded answer the user shouldn't trust.
    ///
    /// The fixture's typical max score is ~0.86. A real-archive query that
    /// finds nothing relevant typically tops out under 0.20. Default sits
    /// well below the fixture floor so eval behavior is unchanged.
    public let answerabilityMinRetrievalScore: Double
    private let engine: any ConfidenceEngine
    /// Returns the fraction of the user's archive past Tier-1 ingest
    /// (chunks + entities + events present). The Engine multiplies
    /// final confidence by max(coverage, 0.5) while < 1.0, so the
    /// Quality Strip can honestly say "Answered from X% of your
    /// archive". T11 close-out.
    ///
    /// The provider returns nil when it COULD NOT MEASURE — a repository that
    /// threw, or one already deallocated. That is deliberately distinct from
    /// 1.0: an unmeasurable coverage used to arrive as "the whole archive is
    /// ingested", which granted the engine's full confidence boost at exactly
    /// the moment the system knew least about its own completeness. See
    /// `unknownIngestCoverage`.
    private let ingestCoverageProvider: (@Sendable () async -> Double?)?
    /// Defensive — filters hostname-shape, stoplist, and weekday
    /// strings out of the rendered "Subjects in scope" line even if
    /// they somehow survived ingestion. nil = no filtering, behaviour
    /// identical to pre-fix.
    private let entityQualityGate: EntityQualityGate?
    /// G2-1 — optional. When present, citation survivors are reordered
    /// by claim-relevance (reranker score) before the intent-aware
    /// global cap truncates. When nil, the cap orders by
    /// `scoreByObject` alone (pre-G2-1 behavior). The reranker itself
    /// degrades gracefully to identity scoring when no provider
    /// supports `.reranking` — so plumbing this through doesn't risk
    /// regression on a heuristic-floor run.
    private let reranker: Reranker?
    /// G2-1.5 — optional. When present, the verifier reads the session
    /// snapshot at verify() time and hands it to the reranker so the
    /// model can resolve pronouns / topic returns against recent turns.
    /// Nil → reranker prompt falls back to the G2-1 question-only form.
    private let sessionProfile: SessionProfile?
    /// P1 citation integrity (release gate F3) — optional. When present,
    /// every built citation must resolve to a real canonical source identity
    /// through one of the approved retrieval layers (chunk / event /
    /// relationship / deterministic evaluation / authority document, plus a
    /// ledger-existence probe). Phantom citations are dropped BEFORE the
    /// reranker; an answer whose citations all fail resolution refuses.
    /// Nil → pre-P1 behavior, preserved for existing unit fixtures.
    private let citationResolver: CitationResolver?
    /// P3-U0 — the identifier-anchor register feed for subject resolution.
    /// nil (tests/legacy wiring) → no charter resolves → footer omitted.
    private let anchorsProvider: (@Sendable () async -> [Entity])?
    /// P5 residual (the live hearings-count gap) — a SHAPE-AWARE event fetch:
    /// existence/count/timeline questions ask the event table directly by the
    /// question's own vocabulary when retrieval surfaced no matching events
    /// (factualLookup retrieval ranks chunks, not milestones, so "how many
    /// hearings" never met the hearing rows). nil → retrieval-only (legacy).
    private let eventsByTitleTokens: (@Sendable ([String]) async -> [Event])?
    /// L5 — the resolved subject's OWN events (its anchors + the documents
    /// that name them). nil → the status shape is not answered here.
    private let eventsForAnchors: (@Sendable ([Entity.ID]) async -> [Event])?
    /// SPEC A1.2 — the abstention receipt's ARCHIVE-WIDE scope: total
    /// documents and passages from the ledger, not the candidate window
    /// (the owner's live not-found said "54 documents" on a 716-document
    /// archive). nil → window counts (legacy rigs).
    private let archiveTotals: (@Sendable () async -> (documents: Int, passages: Int))?

    /// What coverage to assume when it could not be measured: the engine's own
    /// floor for an incomplete ingest. Not a new number — `ingestFactor` already
    /// clamps at `max(coverage, 0.5)` — and chosen because it cannot INFLATE
    /// confidence, which 1.0 did.
    public nonisolated static let unknownIngestCoverage: Double = 0.5

    /// Tier-1 ingest coverage from two counts, with "could not measure" kept
    /// distinct from "nothing to measure".
    ///
    /// - `nil` file count → nil: the denominator is unknown, so the fraction is.
    /// - measured 0 files → 1.0: an empty archive has nothing un-ingested, so
    ///   coverage is trivially complete. This is the ONLY case where 1.0 is
    ///   honest without a measurement of objects.
    /// - `nil` object count → nil: the numerator is unknown.
    public nonisolated static func ingestCoverage(fileCount: Int?, objectCount: Int?) -> Double? {
        guard let fileCount else { return nil }
        guard fileCount > 0 else { return 1.0 }
        guard let objectCount else { return nil }
        return min(1.0, max(0.0, Double(objectCount) / Double(fileCount)))
    }

    public init(
        minimumConfidence: Confidence = Confidence(0.2),
        minimumCitations: Int = 1,
        engine: any ConfidenceEngine = DefaultConfidenceEngine(),
        ingestCoverageProvider: (@Sendable () async -> Double?)? = nil,
        entityQualityGate: EntityQualityGate? = nil,
        reranker: Reranker? = nil,
        sessionProfile: SessionProfile? = nil,
        answerabilityMinRetrievalScore: Double = 0.20,
        citationResolver: CitationResolver? = nil,
        anchorsProvider: (@Sendable () async -> [Entity])? = nil,
        eventsByTitleTokens: (@Sendable ([String]) async -> [Event])? = nil,
        eventsForAnchors: (@Sendable ([Entity.ID]) async -> [Event])? = nil,
        archiveTotals: (@Sendable () async -> (documents: Int, passages: Int))? = nil
    ) {
        self.minimumConfidence = minimumConfidence
        self.minimumCitations = minimumCitations
        self.engine = engine
        self.ingestCoverageProvider = ingestCoverageProvider
        self.entityQualityGate = entityQualityGate
        self.reranker = reranker
        self.sessionProfile = sessionProfile
        self.answerabilityMinRetrievalScore = answerabilityMinRetrievalScore
        self.citationResolver = citationResolver
        self.anchorsProvider = anchorsProvider
        self.eventsByTitleTokens = eventsByTitleTokens
        self.eventsForAnchors = eventsForAnchors
        self.archiveTotals = archiveTotals
    }

    public func verify(
        intent: UserIntent,
        findings: [ExpertFindings],
        retrieval: RetrievalResult
    ) async throws -> VerifiedAnswer {
        let vclock = VerifyClock()
        defer { vclock.dump(intent.rawQuestion) }   // fires at every return
        let claims = findings.flatMap(\.claims)
        let droppedUnverifiable = findings.map(\.droppedUnverifiable).reduce(0, +)
        let intentWindow: DateInterval? = {
            guard let tf = intent.timeframe,
                  let s = tf.start, let e = tf.end, e > s else { return nil }
            return DateInterval(start: s, end: e)
        }()
        // Unknown coverage takes the engine's OWN documented floor for
        // "ingest incomplete" rather than 1.0. Between over- and
        // under-confident on data we could not measure, an evidence-gated
        // product must pick under: 1.0 here silently granted the full boost.
        let measuredCoverage: Double? = await ingestCoverageProvider?()
        let ingestCoverage: Double
        if let measuredCoverage {
            ingestCoverage = measuredCoverage
        } else if ingestCoverageProvider == nil {
            // No provider wired at all (tests, and callers that do not track
            // coverage): unchanged no-op behaviour.
            ingestCoverage = 1.0
        } else {
            ingestCoverage = Self.unknownIngestCoverage
            KalsmritikoshLog.brain.warning(
                "Ingest coverage could not be measured; using the incomplete-ingest floor rather than assuming a fully ingested archive.")
        }
        var report = await engine.evaluate(
            claims: claims,
            droppedUnverifiable: droppedUnverifiable,
            events: retrieval.events,
            intentKind: intent.kind,
            intentWindow: intentWindow,
            ingestCoverage: ingestCoverage,
            now: Self.referenceNow()
        )
        // S2-U1 consumer 3 — the bounded salience advisory (±0.02 max): the
        // mean structural salience across the retrieved chunks nudges the
        // combined confidence as a logged tiebreaker, never a driver.
        if !retrieval.chunks.isEmpty {
            let mean = retrieval.chunks.map(\.chunk.salience).reduce(0, +)
                / Double(retrieval.chunks.count)
            report = engine.applySalienceAdvisory(report, meanCitedSalience: mean)
        }
        vclock.mark("claimEval")
        // P3-U0 — deterministic subject resolution against the anchor register.
        var resolvedCharter: ResolvedSubjectCharter? = nil
        if let provider = anchorsProvider {
            let charter = SubjectResolver.resolve(question: intent.rawQuestion, anchors: await provider())
            KalsmritikoshLog.brain.info("subject.resolution: \(charter.method.rawValue, privacy: .public) — \(charter.receiptLine, privacy: .public)")
            resolvedCharter = charter
        }
        // Per-object ranking signal: best (max) hybrid retrieval score
        // across the chunks in `retrieval.chunks` that belong to a given
        // KnowledgeObject. Objects with no retrieval hit (came in via
        // memory / entity / event layer) sort to the back via -infinity.
        var scoreByObject: [KnowledgeObject.ID: Double] = [:]
        for rc in retrieval.chunks {
            let id = rc.chunk.objectID
            if let existing = scoreByObject[id] {
                if rc.score > existing { scoreByObject[id] = rc.score }
            } else {
                scoreByObject[id] = rc.score
            }
        }
        // Answerability gate (chatmind-inspired). When retrieval clearly
        // didn't find anything similar to the question, refuse early
        // BEFORE running the LLM reranker. This both saves an Ollama
        // round-trip on hopeless queries AND prevents the model from
        // ranking noise into a confident-sounding answer.
        let maxRetrievalScore: Double = scoreByObject.values.max() ?? 0
        if maxRetrievalScore < answerabilityMinRetrievalScore {
            let intentKindRaw = intent.kind.rawValue
            return VerifiedAnswer(
                body: "Investigations Made Easy can't ground an answer to that yet.",
                answerText: nil,
                intentKind: intentKindRaw,
                citations: [],
                confidence: report.combined,
                contradictions: report.contradictions,
                refused: true,
                refusalReason: "Retrieval scores too low (max=\(String(format: "%.3f", maxRetrievalScore)) < \(String(format: "%.2f", answerabilityMinRetrievalScore))) — no confident match in archive.",
                report: report
            )
        }

        // Build citations with: per-claim cap (top-N by score), dedupe
        // across the whole answer by objectID (first claim that wins
        // a given object owns its snippet), and an intent-aware global
        // distinct-document cap applied last.
        var seenObjects = Set<KnowledgeObject.ID>()
        var citations: [VerifiedAnswer.Citation] = []
        // Unit-A: the OUTER claim order shapes the shipped receipt (first
        // claim to reach an object owns its snippet) — rank it by the same
        // key as the answer text (max score → statement), never raw
        // findings order.
        let citationOrderedClaims = claims.sorted { a, b in
            let aScore = a.supportingObjectIDs.compactMap { scoreByObject[$0] }.max() ?? 0
            let bScore = b.supportingObjectIDs.compactMap { scoreByObject[$0] }.max() ?? 0
            if aScore != bScore { return aScore > bScore }
            return a.statement < b.statement
        }
        for claim in citationOrderedClaims {
            // DETERMINISM RULE (pre-V2 unit A, applies to EVERY ranking sort
            // and EVERY top-K cut in the answer path): the ordering key is
            // score → evidentiary tier (where present) → stable content key.
            // A score-only comparator leaves ties to per-process hash order,
            // which changes both citation ORDER and cut MEMBERSHIP run-to-run.
            let ranked = claim.supportingObjectIDs.sorted { lhs, rhs in
                let ls = scoreByObject[lhs] ?? -.infinity
                let rs = scoreByObject[rhs] ?? -.infinity
                if ls != rs { return ls > rs }
                return lhs.uuidString < rhs.uuidString
            }
            for objectID in ranked.prefix(Self.maxCitationsPerClaim) {
                guard !seenObjects.contains(objectID) else { continue }
                seenObjects.insert(objectID)
                citations.append(VerifiedAnswer.Citation(
                    objectID: objectID,
                    eventID: claim.supportingEventIDs.first,
                    snippet: String(claim.statement.prefix(180))
                ))
            }
        }
        // P1 citation-integrity gate (release gate F3). Every citation must
        // resolve to a real canonical source identity through one of the
        // approved retrieval layers — NOT just the chunk-score map, which
        // would wrongly discard event/relationship/authority-backed
        // citations. Phantom objectIDs are dropped here, before the
        // reranker spends work on them; phantom eventID annotations are
        // scrubbed while the citation survives on its objectID authority.
        var droppedPhantomCitations = 0
        if let citationResolver {
            let resolution = await citationResolver.resolve(citations, retrieval: retrieval)
            droppedPhantomCitations = resolution.rejectedObjectIDs.count
            if droppedPhantomCitations > 0 {
                KalsmritikoshLog.brain.warning("EvidenceVerifier: rejected \(droppedPhantomCitations, privacy: .public) phantom citation(s) — objectIDs resolved through no approved retrieval layer")
            }
            if !resolution.scrubbedEventIDs.isEmpty {
                KalsmritikoshLog.brain.warning("EvidenceVerifier: scrubbed \(resolution.scrubbedEventIDs.count, privacy: .public) phantom eventID annotation(s) from citations")
            }
            citations = resolution.citations
        }
        // G2-1 — pairwise relevance scoring of (question, candidate
        // citation snippet) via the reranker. Lifts citation precision
        // by reordering survivors against the actual question text
        // instead of retrieval similarity alone. Returns identity (0.5
        // for every candidate) when no reranker is wired OR when the
        // resolved provider isn't available — preserving the
        // `scoreByObject` ordering and ensuring no regression on the
        // heuristic floor.
        var rerankByObject: [KnowledgeObject.ID: Double] = [:]
        // Runtime A/B/C toggle (KALSMRITIKOSH_RERANKER):
        //   off    → skip reranker entirely (sort by scoreByObject only)
        //   embed  → Apple NLEmbedding bi-encoder (deterministic, sandbox-safe)
        //   <else> → default Ollama prompted scoring (current path)
        // The Ollama path is non-deterministic and not App-Store-shippable;
        // `embed` and `off` are the diagnostic baselines while UPDATE_17B's
        // Core ML cross-encoder is being built.
        // Mode source priority (highest to lowest):
        //   1. KALSMRITIKOSH_RERANKER process env (Xcode scheme arg)
        //   2. UserDefaults key "KALSMRITIKOSH_RERANKER"
        //   3. Default: "ladder" (post-Fast-Eval-#3 decision).
        //
        // FAST-EVAL-FIX (run #3): the Ollama prompted-scoring path
        // produced ±33% multihop recall swings across identical runs
        // (UPDATE_18 §1 documented this; Fast Eval #2 → #3 confirmed
        // it on M1: 1.00 → 0.67 with no code change). The Core ML
        // cross-encoder cascade ("ladder") is deterministic; ship it
        // as the new default. Explicit env / defaults can still flip
        // back to off / embed / ollama for diagnostic runs.
        let envMode = ProcessInfo.processInfo
            .environment["KALSMRITIKOSH_RERANKER"]?
            .lowercased()
        let defaultsMode = UserDefaults.standard
            .string(forKey: "KALSMRITIKOSH_RERANKER")?
            .lowercased()
        // ENGINE POWER — Lightning mode turns the reranker off outright; the
        // deterministic ranking (structure + FTS scores) stands alone.
        let rerankerMode = FeatureFlags.fullPowerModeValue()
            ? (envMode ?? defaultsMode ?? "ladder")
            : "off"
        let rerankerDisabled = (rerankerMode == "off")
        let useEmbeddingReranker = (rerankerMode == "embed")
        let useLadder = (rerankerMode == "ladder")
        // G2-1.5 — bypass the reranker for aggregation-shape questions
        // ("list all", "how many", "across the…"). The reranker scores
        // relevance and would drop the long tail of legitimate evidence
        // that aggregation answers need for coverage. Leaving
        // rerankByObject empty makes the survivor sort fall back to
        // `scoreByObject`, which is what aggregation wants.
        let bypassRerank = Self.isAggregationShape(intent) || rerankerDisabled
        // S2-U1/S2-U4 — mean structural salience per object, computed once:
        // the rerank factor, the slot tiebreak, and the candidate cap all read it.
        var meanSalienceByObject: [KnowledgeObject.ID: Double] = [:]
        do {
            var agg: [KnowledgeObject.ID: (t: Double, n: Int)] = [:]
            for rc in retrieval.chunks {
                let cur = agg[rc.chunk.objectID] ?? (0, 0)
                agg[rc.chunk.objectID] = (cur.t + rc.chunk.salience, cur.n + 1)
            }
            meanSalienceByObject = agg.mapValues { $0.t / Double($0.n) }
        }
        if !citations.isEmpty, !bypassRerank {
            // S2-U4 Fix C — the candidate CAP: the cross-encoder pays seconds
            // per candidate, and low-structure junk was consuming the budget.
            // Candidates enter the reranker in salience × retrieval order,
            // capped; the rest are NEVER dropped from the answer — they just
            // skip the expensive scoring and keep their retrieval ordering
            // (no rerank entry → the MMR relevance falls back to neutral).
            // Total order on ties (unit A law): content key, never hash order.
            let rerankBudget = 12
            let rerankCitations: [VerifiedAnswer.Citation]
            if citations.count > rerankBudget {
                rerankCitations = citations.sorted { a, b in
                    let wa = (meanSalienceByObject[a.objectID] ?? SalienceTable.neutral) * (scoreByObject[a.objectID] ?? 0.5)
                    let wb = (meanSalienceByObject[b.objectID] ?? SalienceTable.neutral) * (scoreByObject[b.objectID] ?? 0.5)
                    if wa != wb { return wa > wb }
                    return a.objectID.uuidString < b.objectID.uuidString
                }.prefix(rerankBudget).map { $0 }
            } else {
                rerankCitations = citations
            }
            let snippets = rerankCitations.map { citation -> String in
                // Prefer a chunk text snippet for the candidate. The
                // citation's own `snippet` (a claim statement) is a
                // weak signal because the claim is what we're scoring
                // AGAINST. Fall back to it only when we have nothing
                // better — typically when the citation came from an
                // event-only claim with no chunk evidence.
                let chunkText = retrieval.chunks
                    .first { $0.chunk.objectID == citation.objectID }?
                    .chunk.text
                return String((chunkText ?? citation.snippet).prefix(400))
            }
            let scores: [Double]
            if useLadder {
                // G2-RERANK-LADDER — composable cascade. Cheap tiers
                // run first; the Core ML cross-encoder tier (Tier 3,
                // costClass 50) returns nil when the .mlpackage isn't
                // bundled yet, so the cascade gracefully falls back to
                // the heuristic tier alone. When BGEReranker.mlpackage
                // lands in Resources/ (UPDATE_17B), Tier 3 activates
                // automatically — no code change here.
                let ladder = RerankerLadder(tiers: [
                    HeuristicKeywordTier(),
                    CoreMLCrossEncoderTier()
                ])
                vclock.rerankCandidates = snippets.count
                let ladderScores = await ladder.score(
                    question: intent.rawQuestion,
                    candidates: snippets
                )
                // Unified path AI-34 (owner 2026-11-22) — not tested yet. With AI on, the prompted reranker's
                // scores are blended (mean) with the ladder's; an identity reply (no model, a failed call) or a
                // short reply leaves the ladder's order exactly as before.
                if let reranker, reranker.blendsWithLadder {
                    let prompted = await reranker.score(question: intent.rawQuestion, candidates: snippets)
                    if prompted.count == ladderScores.count, prompted.contains(where: { $0 != 0.5 }) {
                        scores = zip(ladderScores, prompted).map { ($0 + $1) / 2 }
                    } else {
                        scores = ladderScores
                    }
                } else {
                    scores = ladderScores
                }
            } else if useEmbeddingReranker {
                // Apple-native bi-encoder. Deterministic. No external
                // dep, no Ollama, no LLM noise. Lower ceiling than a
                // cross-encoder but a strict improvement over the
                // current Ollama prompted-scoring path for evals.
                let embedRanker = EmbeddingReranker()
                scores = await embedRanker.score(
                    question: intent.rawQuestion,
                    candidates: snippets
                )
            } else if let reranker {
                // UNIT D — THE RESOLUTION BOUNDARY (owner ruling 2026-09-01):
                // session state may REWRITE THE QUESTION, never touch the
                // evidence. Downstream of resolution the answer is a pure
                // function of (resolved question, stamped ledgerState, pinned
                // clock), so session-derived signals are removed from every
                // scoring surface — including this non-release Ollama branch,
                // which was the session's only downstream read. Conversation
                // context belongs in the question-resolution step upstream of
                // retrieval, receipted via VerifiedAnswer.resolvedQuestion.
                let context = Reranker.Context(
                    intentKind: intent.kind.rawValue,
                    questionShape: Reranker.questionShape(intent.rawQuestion),
                    keyEntities: intent.entityHints,
                    recentTurns: [],
                    mentionedEntities: []
                )
                scores = await reranker.score(
                    question: intent.rawQuestion,
                    context: context,
                    candidates: snippets
                )
            } else {
                // No reranker available; leave rerankByObject empty
                // so the sort falls back to scoreByObject.
                scores = []
            }
            for (i, citation) in rerankCitations.enumerated() where i < scores.count {
                rerankByObject[citation.objectID] = scores[i]
            }
        }
        // S2-U1 consumer 1 — BOUNDED structural-salience factor on the rerank
        // score: ×(0.85 + 0.3 × meanSalience), i.e. ±15% around neutral 0.6's
        // ~1.03. Salience refines relevance ordering; it can never override
        // semantic relevance (the bound) and never touches scoreByObject, so
        // reranker-off runs are byte-identical to before.
        if !rerankByObject.isEmpty {
            for (objectID, score) in rerankByObject {
                guard let mean = meanSalienceByObject[objectID] else { continue }
                rerankByObject[objectID] = score * (0.85 + 0.3 * mean)
            }
        }
        vclock.mark("rerank")

        // UPDATE_14 + G2-MMR — apply the intent-aware global cap on
        // distinct documents. The pre-MMR rule was a pure lexicographic
        // sort on (rerankScore desc, scoreByObject desc). MMR adds a
        // diversity term so aggregation/multihop answers stop piling
        // up many duplicates of the same email thread — the
        // pile-up pattern noted in UPDATE_18 §2 (Revision D).
        //
        // FAST-EVAL-FIX (run #3): factualLookup questions stuck at
        // precision 0.33 for 3 runs because L1 was citing 3 documents
        // when only 1 was expected. When the top retrieval hit is
        // BOTH confident (>=0.85 score) AND clearly ahead of the runner-up
        // (margin >=0.04), the answer almost certainly comes from that
        // single chunk. Tighten the cap to 1 in that case. The same
        // rule benefits semanticSearch and unknown-kind questions.
        let lookupKinds: Set<UserIntent.Kind> = [.factualLookup, .semanticSearch, .unknown]
        var globalCap = Self.intentCitationCap(intent)
        if lookupKinds.contains(intent.kind), !Self.isAggregationShape(intent) {
            let sortedScores = scoreByObject.values.sorted(by: >)
            if let top = sortedScores.first, top >= 0.85,
               (sortedScores.dropFirst().first ?? 0) <= top - 0.04 {
                globalCap = 1
            }
        }
        if citations.count > globalCap {
            citations = Self.applyMMR(
                citations: citations,
                rerankByObject: rerankByObject,
                scoreByObject: scoreByObject,
                lambda: Self.mmrLambda,
                limit: globalCap
            )
        }

        let intentKindRaw = intent.kind.rawValue

        // D-11/D-12 — compile the plan ONCE; when the question names a
        // registered fact field, compose the slot answer from the surfaced
        // facts (their carried evaluations decide surfaceability).
        // The fields the retrieved facts carry, so a when-question can name a specific dated field
        // ("initiated" → recall initiation date) instead of the bare "date".
        let retrievedFields = Set(retrieval.genericFacts.map { FactSchemaRegistry.normalizeField($0.field) })
        // The fields on file also let a question that asks for ONE value reach a field nobody
        // curated ("classification", "recallingfirm"); a curated mapping still wins
        // (SlotFieldResolver.resolve). Timeline, list, count, yes/no and the other composed
        // shapes are not value questions ("timeline of the patent" is not the patent field).
        // A yes/no question about a field ("Is the status for FDA recall X Ongoing?") reaches the field
        // too; YesNoFieldGate then answers yes or no against the value (wide case bench 2026-10-25).
        // An account question ("Summarize the case …", "Describe what happened …") asks for no
        // field, even when its title holds a field's word ("… From Her Employer").
        let asksForValue = !SentenceQuoteComposer.asksWhatHappened(intent.rawQuestion)
            && ([.unresolved, .role].contains(QuestionShapeRouter.route(intent.rawQuestion).shape)
                || (YesNoFieldGate.asksYesNo(intent.rawQuestion) && YesNoFieldGate.fieldPhrase(intent.rawQuestion) != nil))
        let plan = QueryPlanCompiler().compile(intent: intent, category: .fact, queryClass: .ordinary,
                                               knownFields: asksForValue ? retrievedFields : [])
        // A1.2 — the receipt speaks for the WHOLE archive.
        let totals = await archiveTotals?()
        let searchedScope = totals?.documents ?? Set(retrieval.chunks.map(\.chunk.objectID)).count

        // L5 — WHERE A MATTER STANDS is answered from the subject's own dated
        // lifecycle, BEFORE any slot: a stored `status` field holds every
        // value the archive ever stated at once (filed · amendment · draft),
        // while the latest dated milestone is the status now. Only when the
        // subject resolved to anchors; no milestone on file → fall through.
        if QuestionShapeRouter.route(intent.rawQuestion).shape == .status,
           let fetch = eventsForAnchors, let charter = resolvedCharter, !charter.anchors.isEmpty {
            let subjectEvents = await fetch(charter.anchors.map(\.id))
            if let composed = EventAnswerComposer.composeStatus(
                question: intent.rawQuestion, events: subjectEvents, documentsSearched: searchedScope) {
                var body = composed.primaryText
                if let about = charter.footerText { body += "\n\n" + about }
                body += "\n\n(\(composed.receiptLine))"
                KalsmritikoshLog.brain.info("EventAnswerComposer: status answered from \(subjectEvents.count, privacy: .public) subject event(s)")
                return VerifiedAnswer(
                    body: body,
                    answerText: composed.primaryText,
                    intentKind: intent.kind.rawValue,
                    citations: composed.supportingEvents.map {
                        VerifiedAnswer.Citation(objectID: $0.sourceObjectID, eventID: $0.id, snippet: $0.title)
                    },
                    confidence: composed.supportingEvents.first?.confidence ?? report.combined,
                    contradictions: report.contradictions,
                    refused: false,
                    report: report)
            }
        }

        var slot = SlotAnswerComposer.compose(
            slotFieldIDs: plan.slotFieldIDs,
            facts: retrieval.genericFacts,
            evaluations: retrieval.claimEvaluations,
            authorityObjectIDs: retrieval.authorityObjectIDs,
            documentsSearched: searchedScope,
            archivePassages: totals?.passages,
            scoreByObject: scoreByObject,
            salienceByObject: meanSalienceByObject,
            question: intent.rawQuestion)
        // Case bench 2026-10-20: "none of the 53 documents searched carries a decision date"
        // was said about a decision whose first lines state its date — no extractor had filed
        // it as a field, and the absence sentence pre-empted the passages that show it. An
        // absence is only stated when the retrieved passages carry no value of that kind
        // either; otherwise the passages answer.
        if let s = slot, s.isNotFound, let field = plan.slotFieldIDs.first,
           Self.passagesMayCarry(field: field, label: s.requestedLabel,
                                 texts: retrieval.chunks.prefix(12).map(\.chunk.text)) {
            KalsmritikoshLog.brain.info("EvidenceVerifier: field \(field, privacy: .public) not on file, but the passages carry a value of its kind; answering from them")
            slot = nil
        }

        // D-14 — the slot-question confidence profile: a uniquely-attested
        // value from a structured source with no conflict on the requested
        // field floors at 0.8 × coverage factor. Components logged so
        // EvalKit can assert them.
        var effectiveReport = report
        if let slot, !slot.isNotFound {
            let floored = DefaultConfidenceEngine.slotProfileFloor(
                base: report.combined,
                singleCanonicalValue: slot.singleCanonicalValue,
                structuredSource: slot.structuredSource,
                conflictOnRequestedField: slot.isConflict,
                ingestCoverage: ingestCoverage)
            if floored.value != report.combined.value {
                KalsmritikoshLog.brain.info("EvidenceVerifier: slot profile floor \(report.combined.value, privacy: .public) -> \(floored.value, privacy: .public) (single=\(slot.singleCanonicalValue, privacy: .public) structured=\(slot.structuredSource, privacy: .public) conflict=\(slot.isConflict, privacy: .public))")
                effectiveReport = ConfidenceReport(
                    combined: floored,
                    sourceCount: report.sourceCount,
                    distinctSourceObjectIDs: report.distinctSourceObjectIDs,
                    agreementScore: report.agreementScore,
                    contradictions: report.contradictions,
                    droppedUnverifiable: report.droppedUnverifiable,
                    newestEvidenceDate: report.newestEvidenceDate,
                    freshness: report.freshness,
                    coverage: report.coverage,
                    coverageGaps: report.coverageGaps,
                    ingestCoverage: report.ingestCoverage)
            }
        }

        // P3-U2 — an EXISTENCE or COUNT question answers from the event record
        // directly: the composer asks the table the question the general path
        // never asked (the owner watched "Reported:" spam ship while the
        // granted milestone sat retrieved and unread). Deterministic, cited to
        // the event rows, charter footer attached, zero model. Runs only when
        // no slot composed (a named fact field still outranks the shape).
        if slot == nil {
            let shape = QuestionShapeRouter.route(intent.rawQuestion).shape
            let docsSearched = totals?.documents ?? Set(retrieval.chunks.map(\.chunk.objectID)).count
            // P5 residual — the SHAPE-AWARE event fetch: when an event-shaped
            // question's vocabulary matches nothing in the retrieval set (the
            // live hearings-count gap: chunk-ranked retrieval never carried
            // the milestone rows), ask the event table directly by those
            // terms. Deterministic, bounded, cited like any event answer.
            var shapeEvents = retrieval.events
            if [.existence, .count, .timeline, .list].contains(shape),
               let fetch = eventsByTitleTokens {
                let wanted = EventAnswerComposer.vocabularyTerms(in: intent.rawQuestion)
                let alreadyMatched = EventAnswerComposer.matchEvents(
                    question: intent.rawQuestion, events: shapeEvents) ?? []
                if !wanted.isEmpty, alreadyMatched.isEmpty {
                    let fetched = await fetch(wanted)
                    let known = Set(shapeEvents.map(\.id))
                    let fresh = fetched.filter { !known.contains($0.id) }
                    if !fresh.isEmpty {
                        shapeEvents += fresh
                        KalsmritikoshLog.brain.info("EventAnswerComposer: shape-aware fetch added \(fresh.count, privacy: .public) event(s) for \(shape.rawValue, privacy: .public)")
                    }
                }
            }
            let composed: EventAnswerComposition? = {
                // A2.5 — a comparison question outranks its single-shape
                // reading: two labeled cited blocks + date arithmetic.
                if let compared = EventAnswerComposer.composeComparison(
                    question: intent.rawQuestion, events: shapeEvents) {
                    return compared
                }
                switch shape {
                case .existence:
                    return EventAnswerComposer.composeExistence(
                        question: intent.rawQuestion, events: shapeEvents,
                        documentsSearched: docsSearched)
                case .count:
                    return EventAnswerComposer.composeCount(
                        question: intent.rawQuestion, events: shapeEvents,
                        documentsSearched: docsSearched)
                case .timeline:
                    return EventAnswerComposer.composeTimeline(
                        question: intent.rawQuestion, events: shapeEvents,
                        documentsSearched: docsSearched)
                // A2.1 — the last-mile shapes compose deterministically too.
                case .list:
                    return EventAnswerComposer.composeList(
                        question: intent.rawQuestion, events: shapeEvents,
                        documentsSearched: docsSearched)
                case .aggregation:
                    return EventAnswerComposer.composeAggregation(
                        facts: retrieval.genericFacts,
                        documentsSearched: docsSearched)
                default:
                    return nil
                }
            }()
            if let composed {
                var body = composed.primaryText
                if let about = resolvedCharter?.footerText { body += "\n\n" + about }
                body += "\n\n(\(composed.receiptLine))"
                let eventCitations = composed.supportingEvents.map { e in
                    VerifiedAnswer.Citation(objectID: e.sourceObjectID, eventID: e.id, snippet: e.title)
                }
                KalsmritikoshLog.brain.info("EventAnswerComposer: \(shape.rawValue, privacy: .public) answered from \(composed.supportingEvents.count, privacy: .public) event(s)")
                return VerifiedAnswer(
                    body: body,
                    answerText: composed.primaryText,
                    intentKind: intentKindRaw,
                    citations: eventCitations,
                    confidence: composed.isNotFound
                        ? Confidence(0.85)
                        : (composed.supportingEvents.first?.confidence ?? effectiveReport.combined),
                    contradictions: effectiveReport.contradictions,
                    refused: false,
                    report: effectiveReport)
            }
        }

        // Case bench 2026-10-18 — "when did it happen?" leads with the incident's date.
        if slot == nil, let incident = IncidentAnswerComposer.compose(question: intent.rawQuestion, events: retrieval.events, facts: retrieval.genericFacts) {
            var body = incident.text
            if let about = resolvedCharter?.footerText { body += "\n\n" + about }
            return VerifiedAnswer(
                body: body,
                answerText: incident.text,
                intentKind: intentKindRaw,
                citations: incident.events.map {
                    VerifiedAnswer.Citation(objectID: $0.sourceObjectID, eventID: $0.id, snippet: String(($0.summary ?? $0.title).prefix(180)))
                },
                confidence: Confidence(0.8),
                contradictions: effectiveReport.contradictions,
                refused: false,
                report: effectiveReport)
        }

        // P3-U4 — the QUOTE floor runs BEFORE the claims guard: a verbatim
        // quoted sentence needs no LLM claim to stand (the words are the
        // evidence). Genealogy's "when was Edith born" refused here because
        // zero packs produce claims for prose-only archives — the quote is
        // exactly the honest answer.
        // The quote may preempt a CLAIM DUMP (every doc-claim wearing a frame
        // prefix — "Reported:", "Derived:" — is a restated fact, not an
        // answer) or an empty claim set; it never preempts real composed
        // prose (an FM sentence carries no frame prefix).
        let framePrefixes = ["The source says:", "Reported:", "Corroborated:", "Derived:", "User-confirmed:", "Inference:", "Conflicting accounts:"] // jargon-ok: DETECTOR list — recognizes legacy frames; the banned token is never produced
        let substantiveDocClaims = claims.filter { !$0.supportingObjectIDs.isEmpty }
        // A model-free expert's claim that is only the head of a retrieved passage ("chunk.text.prefix(220)")
        // is a dump too, not composed prose (user evaluation 2026-11-02, M3: such claims kept the quote floor
        // and the honest not-found from running, and five passage heads were joined as the answer).
        func squash(_ t: String) -> String { t.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
        let passageHeads = retrieval.chunks.map { squash($0.chunk.text) }
        let claimsAreDumpOnly = substantiveDocClaims.allSatisfy { c in
            if framePrefixes.contains(where: { c.statement.hasPrefix($0) }) { return true }
            let st = squash(c.statement.trimmingCharacters(in: CharacterSet(charactersIn: "…. ")))
            return st.count >= 40 && passageHeads.contains { $0.hasPrefix(st) }
        }
        // "Was invoice 432 paid?" — a yes/no about one identified thing's state, from the clauses that name it
        // (user evaluation 2026-11-02, M3: answered with a dump of three emails). Preempts only a dump.
        if slot == nil, claimsAreDumpOnly, let asked = StateQuestionAnswerer.parse(intent.rawQuestion),
           let outcome = StateQuestionAnswerer.answer(asked, chunks: retrieval.chunks) {
            let text = StateQuestionAnswerer.render(outcome, asked)
            let cited: [StateQuestionAnswerer.Clause]
            switch outcome {
            case .stated(let c): cited = [c]
            case .onlyOpposite(let cs): cited = cs
            case .conflicting(let yes, let no): cited = [yes, no]
            }
            KalsmritikoshLog.brain.info("StateQuestionAnswerer: \(asked.state, privacy: .public) from \(cited.count, privacy: .public) clause(s)")
            return VerifiedAnswer(
                body: text + "\n\n(Quoted verbatim from the cited documents; no model was consulted.)",
                answerText: text,
                intentKind: intentKindRaw,
                citations: cited.map { VerifiedAnswer.Citation(objectID: $0.chunk.objectID, chunkID: $0.chunk.id, snippet: String($0.text.prefix(180))) },
                confidence: Confidence(0.75),
                contradictions: effectiveReport.contradictions,
                refused: false,
                report: effectiveReport)
        }
        // A1 (module .actorComposer) — a who-did-this question is answered by the
        // passage that NAMES THE ACTING PARTY performing the action, not a field
        // dump. Fires only for actor-shaped questions when the quoted sentence both
        // carries an action verb and names an actor; otherwise falls through to the
        // generic paths unchanged. Off ⇒ skipped.
        if KnowledgeModuleFlags.isEnabled(.actorComposer),
           QuestionShapeRouter.detect(intent.rawQuestion) == .actor,
           let quoted = SentenceQuoteComposer.compose(question: intent.rawQuestion, chunks: retrieval.chunks) {
            let selector = PassageAnswerSelector()
            if selector.mentionsActionVerb(quoted.sentence), selector.containsNamedActor(quoted.sentence) {
                var body = SentenceQuoteComposer.render(quoted)
                body += "\n\n(\(quoted.receiptLine))"
                KalsmritikoshLog.brain.info("Actor composer: named-actor answer from chunk \(quoted.chunkID.uuidString.prefix(8), privacy: .public)")
                // Real-case v2 interim review (2026-11-04): an off-target passage is the closest passage, not 0.8.
                return EvidenceOnTarget.checked(question: intent.rawQuestion, VerifiedAnswer(
                    body: body,
                    answerText: SentenceQuoteComposer.render(quoted),
                    intentKind: intentKindRaw,
                    citations: [VerifiedAnswer.Citation(objectID: quoted.objectID, chunkID: quoted.chunkID,
                                                        snippet: String(quoted.sentence.prefix(180)))],
                    confidence: Confidence(0.8),
                    contradictions: effectiveReport.contradictions,
                    refused: false,
                    report: effectiveReport), chunks: retrieval.chunks)
            }
        }
        // An account question ("What did NHTSA find in …?") answered by the document's own account
        // under its Summary/Findings heading — the document's words outrank restated claims
        // (evidence-only round 2026-10-24: the record's label block was dumped instead).
        if slot == nil, let account = SentenceQuoteComposer.headedAccount(question: intent.rawQuestion, chunks: retrieval.chunks) {
            var body = SentenceQuoteComposer.render(account)
            if let about = resolvedCharter?.footerText { body += "\n\n" + about }
            body += "\n\n(\(account.receiptLine))"
            KalsmritikoshLog.brain.info("SentenceQuoteComposer: headed account from chunk \(account.chunkID.uuidString.prefix(8), privacy: .public)")
            return VerifiedAnswer(
                body: body,
                answerText: SentenceQuoteComposer.render(account),
                intentKind: intentKindRaw,
                citations: [VerifiedAnswer.Citation(objectID: account.objectID, chunkID: account.chunkID,
                                                    snippet: String(account.sentence.prefix(180)))],
                confidence: Confidence(0.8),
                contradictions: effectiveReport.contradictions,
                refused: false,
                report: effectiveReport)
        }
        // A count over numbered entries ("Employee #1:", "Employee #2:") counts them.
        if slot == nil, let counted = NumberedEntryCount.compose(question: intent.rawQuestion, chunks: retrieval.chunks) {
            var body = counted.render()
            if let about = resolvedCharter?.footerText { body += "\n\n" + about }
            body += "\n\n(Counted from the numbered entries in the cited document; no model was consulted.)"
            KalsmritikoshLog.brain.info("NumberedEntryCount: \(counted.count, privacy: .public) \(counted.noun, privacy: .public) entr(ies)")
            return VerifiedAnswer(
                body: body,
                answerText: counted.render(),
                intentKind: intentKindRaw,
                citations: [VerifiedAnswer.Citation(objectID: counted.objectID, chunkID: counted.chunkID,
                                                    snippet: String(counted.entries.joined(separator: "; ").prefix(180)))],
                confidence: Confidence(0.8),
                contradictions: effectiveReport.contradictions,
                refused: false,
                report: effectiveReport)
        }
        if slot == nil, claimsAreDumpOnly,
           let quoted = SentenceQuoteComposer.compose(question: intent.rawQuestion, chunks: retrieval.chunks) {
            var body = SentenceQuoteComposer.render(quoted)
            if let about = resolvedCharter?.footerText { body += "\n\n" + about }
            body += "\n\n(\(quoted.receiptLine))"
            KalsmritikoshLog.brain.info("SentenceQuoteComposer: quoted answer from chunk \(quoted.chunkID.uuidString.prefix(8), privacy: .public)")
            // Real-case v2 interim review (2026-11-04): a title line, another record's passage or one that
            // gives no asked value is shown as the closest passage at low confidence, never at 0.8.
            return EvidenceOnTarget.checked(question: intent.rawQuestion, VerifiedAnswer(
                body: body,
                answerText: SentenceQuoteComposer.render(quoted),
                intentKind: intentKindRaw,
                citations: [VerifiedAnswer.Citation(objectID: quoted.objectID, chunkID: quoted.chunkID,
                                                    snippet: String(quoted.sentence.prefix(180)))],
                confidence: Confidence(0.8),
                contradictions: effectiveReport.contradictions,
                refused: false,
                report: effectiveReport), chunks: retrieval.chunks)
        }

        // P5 residual — THE "Reported:" KILL: a question that asks for one
        // specific value, whose only material is frame-prefixed restatements
        // (no slot, no quotable sentence), has NO answer in that material.
        // The honest not-found outranks the dump — the fact-spam class the
        // owner witnessed can never render again for a value question.
        if slot == nil, claimsAreDumpOnly, !substantiveDocClaims.isEmpty,
           QuestionShapeRouter.seeksSpecificValue(intent.rawQuestion) {
            KalsmritikoshLog.brain.info("EvidenceVerifier: value question with dump-only claims — honest not-found outranks the dump")
            return VerifiedAnswer(
                body: "Investigations Made Easy can't ground an answer to that yet.",
                answerText: nil,
                intentKind: intentKindRaw,
                citations: [],
                confidence: effectiveReport.combined,
                contradictions: effectiveReport.contradictions,
                refused: true,
                refusalReason: "The question asks for a specific value that no extracted field or quotable sentence carries.",
                report: effectiveReport)
        }

        // P2.3 — THE SLOT LAW: called with no expert findings (MasterBrain's
        // door for role questions), a clean slot — one canonical, structured,
        // conflict-free value — is the answer, cited to the document that
        // carries it. Any other slot state still needs expert claims below.
        if claims.isEmpty, let slot, !slot.isNotFound, !slot.isConflict,
           slot.singleCanonicalValue, slot.structuredSource, let source = slot.supportingObjectIDs.first {
            let rendered = renderAnswer(intent: intent, findings: [], retrieval: retrieval,
                                        report: effectiveReport, plan: plan, slot: slot,
                                        resolvedCharter: resolvedCharter)
            return VerifiedAnswer(
                body: rendered.body,
                answerText: rendered.answerText,
                intentKind: intentKindRaw,
                citations: [VerifiedAnswer.Citation(objectID: source, snippet: slot.citedValue ?? slot.primaryText)],
                confidence: effectiveReport.combined,
                contradictions: effectiveReport.contradictions,
                refused: false,
                refusalReason: nil,
                report: effectiveReport)
        }

        guard !claims.isEmpty,
              effectiveReport.combined >= minimumConfidence,
              citations.count >= minimumCitations
        else {
            return VerifiedAnswer(
                body: "Investigations Made Easy can't ground an answer to that yet.",
                answerText: nil,
                intentKind: intentKindRaw,
                citations: [],
                confidence: effectiveReport.combined,
                contradictions: effectiveReport.contradictions,
                refused: true,
                refusalReason: claims.isEmpty
                    ? "No expert produced any claim."
                    : (citations.count < minimumCitations && droppedPhantomCitations > 0)
                        ? "All candidate citations failed canonical source resolution (\(droppedPhantomCitations) phantom citation(s) rejected)."
                        : "Evidence below confidence threshold (\(minimumConfidence.value)).",
                report: effectiveReport
            )
        }

        let rendered = renderAnswer(intent: intent, findings: findings, retrieval: retrieval,
                                    report: effectiveReport, plan: plan, slot: slot,
                                    resolvedCharter: resolvedCharter)
        return VerifiedAnswer(
            body: rendered.body,
            answerText: rendered.answerText,
            intentKind: intentKindRaw,
            citations: citations,
            confidence: effectiveReport.combined,
            contradictions: effectiveReport.contradictions,
            refused: false,
            refusalReason: nil,
            report: effectiveReport,
            walkSteps: retrieval.walkSteps
        )
    }

    /// Rendered answer split into the synthesized response (`answerText`)
    /// and the full UI body (`body`, which appends a small retrieval
    /// footer). Splitting these out is what UPDATE_13 Item 3/4 needs:
    /// eval metrics score against `answerText` so an expected name in
    /// the footer can no longer satisfy keyword-hit by coincidence.
    private struct RenderedAnswer {
        let body: String
        let answerText: String
    }

    private func renderAnswer(
        intent: UserIntent,
        findings: [ExpertFindings],
        retrieval: RetrievalResult,
        report: ConfidenceReport,
        plan: QueryPlan,
        slot: SlotAnswerComposition?,
        resolvedCharter: ResolvedSubjectCharter? = nil
    ) -> RenderedAnswer {
        // 0) D-12/D-15 — a slot question renders the ONE composed sentence
        //    (value, explicit conflict, or field-named honest not-found) as
        //    the primary answer. Everything the old path dumped (other
        //    fields, subjects, cautions) stays in the detail footer.
        let docClaims = findings.flatMap(\.claims).filter { !$0.supportingObjectIDs.isEmpty }
        let answerText: String
        // P3-U4 (SR-7's deterministic floor) — when the answer lives in PROSE
        // no pack extracts, the strongest honest sentence is QUOTED VERBATIM
        // as the primary: a quote cannot hallucinate. It outranks the claim
        // dump (which stays in the body); a named fact field (slot) still
        // outranks the quote. The FM paraphrase, when available, composes
        // ABOVE this floor in a later unit — this line never goes away.
        if let slot {
            answerText = slot.primaryText
        } else if !docClaims.isEmpty {
            // G2-RENDER-FIX (Fast Eval #2 follow-up) — rank doc-claims
            // by the maximum retrieval score across the KOs they cite,
            // not by expert-iteration order. With synthetic-questions
            // + QA-pairs + Tier 3 in the cascade, many experts now
            // produce many doc-grounded claims; the original `.prefix(5)`
            // truncation was dropping the claim that cited the #1-ranked
            // chunk (e.g. contract.md on T3 question 3) in favour of
            // whichever expert finished first. Surfacing the
            // best-evidenced claims first keeps the rendered answer
            // text aligned with the citation list.
            var scoreByObject: [KnowledgeObject.ID: Double] = [:]
            for rc in retrieval.chunks {
                let id = rc.chunk.objectID
                if let prior = scoreByObject[id], prior >= rc.score { continue }
                scoreByObject[id] = rc.score
            }
            let rankedDocClaims = docClaims.sorted { a, b in
                let aScore = a.supportingObjectIDs
                    .compactMap { scoreByObject[$0] }.max() ?? 0
                let bScore = b.supportingObjectIDs
                    .compactMap { scoreByObject[$0] }.max() ?? 0
                if aScore != bScore { return aScore > bScore }
                // Unit-A tie-break: stable content key, so the .prefix(5)
                // cut has deterministic MEMBERSHIP, not just ordering.
                return a.statement < b.statement
            }
            // W-2 (owner witness) — IDENTICAL rendered statements collapse to
            // one: post-drain, several documents carry the same fact, and the
            // same "Reported: …" line printed five times reads as noise, not
            // corroboration. First occurrence wins (the ranked order stands).
            var seenStatements = Set<String>()
            answerText = rankedDocClaims
                .filter { seenStatements.insert($0.statement).inserted }
                .prefix(5)
                .map(\.statement)
                .joined(separator: " ")
        } else {
            // 2) No document-grounded claims. Fall back to whatever
            //    claims any expert produced — typically event bullets.
            //    Still better than an entity dump.
            let anyClaims = findings.flatMap(\.claims)
            if anyClaims.isEmpty {
                answerText = "No expert produced findings for that question."
            } else {
                answerText = anyClaims
                    .prefix(5)
                    .map { "\u{2022} \($0.statement)" }
                    .joined(separator: "\n")
            }
        }

        // 3) Optional retrieval footer: subjects + an agreement note.
        //    This is for the user's situational awareness; it does NOT
        //    contribute to keyword-hit scoring.
        var footerParts: [String] = []
        // D-12 — the other fields on file, compacted to one detail line.
        if let also = slot?.alsoOnFile {
            footerParts.append(also)
        }
        // P3-U0 — the subject line is the RESOLUTION's output, never retrieval
        // bycatch (the owner's live "Bill Delhi" finding). A resolved charter
        // renders "About: …"; no charter → the line is OMITTED. The old mined
        // subjects-in-scope heading is dead on this path.
        if let about = resolvedCharter?.footerText {
            footerParts.append(about)
        }

        // RET-006 — honest sufficiency disclosure: if the question asked for specific
        // fields the retrieved evidence does not contain, say so neutrally rather than
        // leaving a vague gap. Absence is disclosed, never presented as proof.
        // D-15: a slot question's absence is already the PRIMARY sentence,
        // named precisely — the generic footer line would duplicate it.
        if slot == nil {
            let sufficiency = EvidenceSufficiencyAssessor()
                .assess(plan: plan, evidenceTexts: retrieval.chunks.map(\.chunk.text))
            let disclosure = sufficiency.disclosure()
            if !disclosure.isEmpty {
                footerParts.append(disclosure)
            }
        }
        // CLM-001/CLM-002 — the causal and verbatim-grounding guards exist
        // for MODEL prose. A slot answer is deterministic ledger data whose
        // citations already bind it to its block — and canonical money
        // rendering ("Rs20,000 INR" → "₹20,000") would trip the verbatim
        // check falsely. Guards run on the generated paths only.
        if slot == nil {
            let causalCaution = CausalLanguageGuard()
                .assess(claims: [answerText], evidenceTexts: retrieval.chunks.map(\.chunk.text))
            if !causalCaution.isEmpty {
                footerParts.append(causalCaution)
            }
            let grounding = ClaimGrounding().check(claim: answerText, evidenceTexts: retrieval.chunks.map(\.chunk.text))
            if grounding.hasUngroundedMaterial {
                footerParts.append("Caution: not found verbatim in the evidence: "
                    + grounding.ungroundedTokens.joined(separator: ", ") + ".")
            }
        }
        // D-14 — the disagreement note is scoped: on a slot question it
        // appears only when the disagreement touches the REQUESTED field
        // (the composed conflict); disagreements about unrequested fields
        // belong in the detail, not stamped across a clean single-value
        // answer. Non-slot questions keep the global-agreement behavior.
        if let slot {
            if slot.isConflict {
                // W-5.5 — count-aware: "both" is only honest for two.
                let phrase = slot.conflictValueCount > 2
                    ? "all \(slot.conflictValueCount) values are shown above"
                    : "both values are shown above"
                footerParts.append("Note: your sources disagree on \(slot.requestedLabel.lowercased()) — \(phrase).")
            }
        } else if report.agreementScore <= 0.6 {
            // User evaluation 2026-11-02, M3: a low agreement score among the readings is not a recorded
            // contradiction, and "your sources disagree" beside "Conflicts: 0" told the reader two things.
            footerParts.append("Note: the readings of these sources only partly agree — check the cited passages before relying on this.")
        }
        let body: String
        if footerParts.isEmpty {
            body = answerText
        } else {
            body = answerText + "\n\n---\n" + footerParts.joined(separator: "\n")
        }
        return RenderedAnswer(body: body, answerText: answerText)
    }

    private func subjectHeading(intent: UserIntent, retrieval: RetrievalResult) -> String {
        var subjects: [String] = []
        switch intent.scope {
        case .project(let name): subjects.append("Project \(name)")
        case .person(let name): subjects.append(name)
        case .organization(let name): subjects.append(name)
        case .folder(let path): subjects.append(path)
        case .global: break
        }
        for hint in intent.entityHints.prefix(6) where hint.count > 2 {
            if !subjects.contains(where: { $0.localizedCaseInsensitiveContains(hint) }) {
                subjects.append(hint)
            }
        }
        // Pull strong organization / project / person entities from
        // retrieved evidence to ground the answer body in named subjects.
        // Defensively re-filter through EntityQualityGate so the rendered
        // line never surfaces hostname-shape / stoplist / weekday strings
        // even if a pre-T13.4 row survived in the canonical table.
        // D-13 — presentation hygiene: keepsForPresentation is STRICTER than
        // shouldKeep (mail/infra brands like "Gmail"/"Smtpnet" stay in the
        // ledger but never print as subjects).
        let strong = retrieval.entities
            .filter { $0.kind == .organization || $0.kind == .person || $0.kind == .project || $0.kind == .vendor || $0.kind == .client }
            .filter { entityQualityGate?.keepsForPresentation($0) ?? true }
            .sorted {
                // Unit-A tie-break for the .prefix(6) membership cut.
                if $0.confidence != $1.confidence { return $0.confidence > $1.confidence }
                return $0.value < $1.value
            }
            .prefix(6)
            .map(\.value)
        for value in strong where value.count > 2 {
            if !subjects.contains(where: { $0.localizedCaseInsensitiveContains(value) }) {
                subjects.append(value)
            }
        }
        // Domain mining: walk emails encountered in retrieved evidence and
        // surface the organizational domains they came from (e.g.
        // "supplier-abc.example" → "Supplier ABC").
        let emails = retrieval.entities
            .filter { $0.kind == .emailAddress }
            .compactMap { $0.normalizedValue ?? $0.value }
        var domains = Set<String>()
        for email in emails {
            if let at = email.firstIndex(of: "@") {
                let domain = String(email[email.index(after: at)...])
                guard let head = domain.split(separator: ".").first.map(String.init)
                else { continue }
                let label = head
                    .split(separator: "-")
                    .map { token -> String in
                        let s = String(token)
                        // Preserve obvious acronyms (<= 4 chars, alphabetic).
                        if s.count <= 4 && s.allSatisfy(\.isLetter) {
                            return s.uppercased()
                        }
                        return s.prefix(1).uppercased() + s.dropFirst().lowercased()
                    }
                    .joined(separator: " ")
                if !label.isEmpty { domains.insert(label) }
            }
        }
        for label in domains where label.count > 2 {
            // D-13 — a mined domain stem is only org-shaped when the domain
            // was multi-token ("supplier-abc.example" → "Supplier ABC"). Single-
            // token stems are almost always infrastructure ("Gmail",
            // "Hxcore", "Smtpnet") — the mail's plumbing, not a subject.
            guard label.contains(" ") else { continue }
            // Same gate check via a synthesized organization entity so
            // hostname-shape domain stems (Tyzpr01mb4530, Seqmbx01) get
            // filtered before they ever reach the rendered line.
            if let gate = entityQualityGate {
                let probe = Entity(
                    kind: .organization,
                    value: label,
                    sourceObjectID: UUID(),
                    confidence: .medium
                )
                if !gate.keepsForPresentation(probe) { continue }
            }
            if !subjects.contains(where: { $0.localizedCaseInsensitiveContains(label) }) {
                subjects.append(label)
            }
        }
        // D-13 — drop empty/whitespace entries and case-insensitive dupes
        // before joining; the screenshot's footer carried both.
        var seen = Set<String>()
        let cleaned = subjects
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
        return cleaned.isEmpty ? "" : "Subjects in scope: \(cleaned.joined(separator: ", "))."
    }
}
