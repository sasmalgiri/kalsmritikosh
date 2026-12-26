//
//  AppState+PageReading.swift
//  Kalsmritikosh
//
//  Owner decision 2026-11-30 — the AI reads page IMAGES of a case's documents as a second reader of the page, in the
//  BACKGROUND after an answer (the person keeps working): the pages the Mac read poorly (every page on Highest Precision),
//  rendered from the document's exact bytes, sent in batches of four that run in parallel (a failed batch does not stop the
//  others), each page stored in the encrypted ledger as soon as its batch returns (v224 ai_page_readings) — so a stopped
//  reading resumes with the pages still missing, and nothing is kept outside the ledger. Progress (pages read of pages
//  planned) is shown in the activity list. Evidence reading W2 (owner 2026-12-18): each page's AI reading is a DRAFT for
//  the case's reviewers (TranscriptionReviewRepository); the case reads it only once a person approved that exact
//  transcription (ApprovedTextResolver) — it is no longer attached beside the document's text automatically.
//
//  Sent under the case's AI permission (the case's documents — their page images are the same documents) and the same
//  provider eligibility checks as every document send (OnlineCloudProvider.readPageImages).
//

import CryptoKit
import Foundation
import os

extension AppState {
    /// The file types the AI can read as page images (PDF pages, or a picture as page 1).
    static let pageImageExtensions: Set<String> = ["pdf", "png", "jpg", "jpeg", "heic", "heif", "tif", "tiff", "webp"]

    /// Read the planned pages of these document versions from their images. Returns how many pages were stored.
    /// Deep-dive fixes (2026-12-02): only the versions the case reading sent, under its clearance and the case permission
    /// (none of it without the permission: a withdrawn permission stops it, silently — nothing is asked from the background);
    /// a page the AI read as empty is stored as read (it is not sent and paid for again); a non-image document is skipped
    /// before its bytes are copied; nothing is stored after the work is cancelled (a case erased meanwhile).
    @discardableResult
    func readCasePagesWithAI(caseID: UUID, clearance: CloudSourceClearance, versions: Set<UUID>, level: PrecisionChecks.Level) async -> Int {
        guard OnlineSettings.cloudAllowed, let db = database, let provider = onlineProvider, await provider.isAvailable() else { return 0 }
        let permitted = CaseReadPermittedSet(caseID: caseID, versions: clearance.versions)
        guard CaseReadPermissionStore.live.isGranted(caseID: caseID, fingerprint: permitted.fingerprint) else { return 0 }
        let repo = AIPageReadingRepository(database: db)
        let review = TranscriptionReviewRepository(database: db)
        let reports = SourcePageReadingService(database: db)
        let resolver = SourceVersionByteResolver(database: db, vault: evidenceVault)
        // The plan: each document version's pages still to read (image files only).
        var jobs: [(object: UUID, version: UUID, pages: [Int])] = []
        for (object, permittedVersions) in clearance.versions.sorted(by: { $0.key.uuidString < $1.key.uuidString }) {
            for version in permittedVersions.intersection(versions).sorted(by: { $0.uuidString < $1.uuidString }) {
                guard let report = try? await reports.report(sourceVersionID: version) else { continue }
                let ext = (report.filename as NSString).pathExtension.lowercased()
                guard Self.pageImageExtensions.contains(ext) else { continue }
                let done = Set((try? await repo.latest(sourceVersionID: version))?.keys.map { $0 } ?? [])
                // L4: a page sent twice in this launch without coming back marked is not sent again until relaunch.
                let all = AIPageReadingPlan.pages(report: report, level: level, alreadyRead: done)
                var pages = AIPageReadingPlan.pages(report: report, level: level,
                                                    alreadyRead: done.union(AIPageReadingPlan.exhausted(version: version, pages: all)))
                // A4 (2026-12-22): and every page the AI judged handwritten or mixed, or whose Mac reading it found garbled or
                // in the wrong language — its own reading is offered to the reviewer as a draft beside the Mac's.
                let flagged = ((try? await MachineReadingRiskRepository(database: db).pagesForSecondReading(sourceVersionID: version)) ?? [])
                    .subtracting(done).subtracting(AIPageReadingPlan.exhausted(version: version, pages: all))
                pages = Array(Set(pages).union(flagged)).sorted()
                if !pages.isEmpty { jobs.append((object, version, pages)) }
            }
        }
        let planned = jobs.reduce(0) { $0 + $1.pages.count }
        guard planned > 0 else { return 0 }
        let activity = BackgroundActivity.begin("AI reading \(planned) page image\(planned == 1 ? "" : "s") of \(jobs.count) document\(jobs.count == 1 ? "" : "s")", total: planned)
        defer { BackgroundActivity.finish(activity) }
        let done = OSAllocatedUnfairLock(initialState: 0)
        let stored = OSAllocatedUnfairLock(initialState: 0)
        let model = OnlineSnapshot.current().model
        for job in jobs {
            if Task.isCancelled { break }
            // Second review (2026-12-02): a permission withdrawn ("Stop AI for this case") or lapsed during the run stops it
            // before the next document — nothing is asked and nothing more is sent.
            guard CaseReadPermissionStore.live.isGranted(caseID: caseID, fingerprint: permitted.fingerprint) else { break }
            let resolved: SourceVersionByteResolver.Resolved
            do { resolved = try await resolver.resolve(sourceVersionID: job.version, at: Date()) } catch {
                KalsmritikoshLog.app.error("AI page reading: document bytes not available: \(error.localizedDescription, privacy: .public)")
                continue
            }
            defer { try? FileManager.default.removeItem(at: resolved.cleanupDirectory) }
            let isPDF = resolved.sourceType == .pdf
            guard isPDF || [.png, .jpg, .heic, .tiff, .webp].contains(resolved.sourceType),
                  let bytes = try? Data(contentsOf: resolved.snapshotURL, options: .mappedIfSafe) else { continue }
            // Rendering and hashing the pages is heavy: off the main actor.
            let pages = job.pages
            let original: String?
            do { original = try await review.originalSHA256(sourceVersionID: job.version) } catch {
                KalsmritikoshLog.app.error("AI page reading: the original's digest is unreadable: \(String(describing: error), privacy: .public)")
                original = nil
            }
            let images = await Task.detached(priority: .utility) { ScanRescue.pageImages(bytes: bytes, isPDF: isPDF, pages: pages) }.value
            // The rendering does not see the cancel (detached): checked as soon as it returns.
            if Task.isCancelled { break }
            let batches = stride(from: 0, to: images.count, by: AIPageReadingPlan.pagesPerRequest).map {
                Array(images[$0..<min($0 + AIPageReadingPlan.pagesPerRequest, images.count)])
            }
            let fileName = resolved.identityURL.lastPathComponent
            // The torrent way: the batches run in parallel under the AIMD limiter; a failed batch is retried on the next
            // pass (its pages are not in the ledger), the others are kept — at most `AIPageReadingPlan.maxSendsPerLaunch` sends
            // of a page per launch (L4).
            let results = await CaseReadPermittedSet.$current.withValue(permitted) {
                await AdaptiveConcurrency.mapResults(batches, cap: min(4, AdaptiveConcurrency.aiCap())) { batch in
                    AIPageReadingPlan.noteSent(version: job.version, pages: batch.map(\.page))
                    let reply = try await provider.readPageImages(batch.map(\.image), fileName: fileName, clearance: clearance)
                    let byPage = AIPageReadingPlan.split(reply, pages: batch.map(\.page))
                    for item in batch {
                        try Task.checkCancellation()
                        // A page the reply marks with no text under it (blank, unreadable) is stored as read with no text,
                        // so it is not sent again. Second review (2026-12-02): a page the reply does not mark at all (a
                        // cut-off or unmarked reply) is not stored and is retried next time, as is a failed request.
                        guard let text = byPage[item.page] else { continue }
                        let readingID = UUID()
                        try await repo.record(id: readingID, objectID: job.object, sourceVersionID: job.version, page: item.page,
                                              text: text, model: model, imageSHA256: item.sha256, level: level)
                        stored.withLock { $0 += 1 }
                        // Evidence reading W2 (owner 2026-12-18) — the row above is the retry marker. The reading itself is kept
                        // verbatim as a raw reading (an empty reply as `empty`, never text) and offered to this case's reviewers
                        // as a draft of the page; it is case text only once a person approves it (ApprovedTextResolver).
                        guard let original else { continue }
                        do {
                            let raw = try await review.recordRawReading(id: readingID, sourceVersionID: job.version, objectID: job.object,
                                                                        span: .page(item.page), method: .ai, engine: model, origin: .pageReading,
                                                                        text: text, imageSHA256: item.sha256)
                            try await review.suggest(caseID: caseID, raw: raw, originalSHA256: original)
                        } catch {
                            KalsmritikoshLog.app.error("AI page reading: draft for review not recorded (registered at the next case reading): \(String(describing: error), privacy: .public)")
                        }
                    }
                    BackgroundActivity.update(activity, done: done.withLock { $0 += batch.count; return $0 })
                    return byPage.count
                }
            }
            for case .failure(let error) in results where !(error is CancellationError) {
                KalsmritikoshLog.app.error("AI page reading: a batch failed (retried next time): \(OnlineFailure.scrubbed(String(describing: error)), privacy: .public)")
            }
        }
        return stored.withLock { $0 }
    }

    /// Release list A3 (owner 2026-12-21: "With Online on and the user's key, Claude looks at each picture and says printed
    /// or handwritten (A4 path, consent and credits apply). Without Online, pictures stay in the to-check queue.") — the
    /// pages of these versions the Mac read from a picture, judged by the online AI, under the same case permission and
    /// clearance as the page reading above. Each judgement is stored (v240 machine_reading_kinds) and only a page judged
    /// PRINTED can be used unchecked (MachineReadingRisk). Returns how many pages were judged.
    @discardableResult
    func classifyCasePagesWithAI(caseID: UUID, clearance: CloudSourceClearance, versions: Set<UUID>) async -> Int {
        guard OnlineSettings.cloudAllowed, !PrivacyGate.shared.offlineNoLLM,
              let db = database, let provider = onlineProvider, await provider.isAvailable() else {
            KalsmritikoshLog.app.notice("Page kinds: not asked — Online is off, fully private, or no provider is available")
            return 0
        }
        let permitted = CaseReadPermittedSet(caseID: caseID, versions: clearance.versions)
        guard CaseReadPermissionStore.live.isGranted(caseID: caseID, fingerprint: permitted.fingerprint) else {
            KalsmritikoshLog.app.notice("Page kinds: not asked — the case's AI permission does not cover these documents")
            return 0
        }
        let risk = MachineReadingRiskRepository(database: db)
        let resolver = SourceVersionByteResolver(database: db, vault: evidenceVault)
        var jobs: [(object: UUID, version: UUID, pages: [Int], readings: [Int: String])] = []
        for (object, permittedVersions) in clearance.versions.sorted(by: { $0.key.uuidString < $1.key.uuidString }) {
            for version in permittedVersions.intersection(versions).sorted(by: { $0.uuidString < $1.uuidString }) {
                let pages: [Int]
                var readings: [Int: String] = [:]
                do {
                    pages = try await risk.pagesToJudge(objectID: object, sourceVersionID: version)
                    for page in pages { readings[page] = try await risk.macReading(objectID: object, page: page) }
                } catch {
                    KalsmritikoshLog.app.error("Page kinds: pages to judge unreadable: \(String(describing: error), privacy: .public)")
                    continue
                }
                if !pages.isEmpty { jobs.append((object, version, pages, readings)) }
            }
        }
        let planned = jobs.reduce(0) { $0 + $1.pages.count }
        KalsmritikoshLog.app.notice("Page kinds: \(planned, privacy: .public) page picture(s) of \(jobs.count, privacy: .public) document(s) to judge (\(versions.count, privacy: .public) version(s) offered)")
        guard planned > 0 else { return 0 }
        let activity = BackgroundActivity.begin("AI checking \(planned) page picture\(planned == 1 ? "" : "s"): printed or handwritten, and the Mac's reading", total: planned)
        defer { BackgroundActivity.finish(activity) }
        let done = OSAllocatedUnfairLock(initialState: 0)
        let stored = OSAllocatedUnfairLock(initialState: 0)
        let model = OnlineSnapshot.current().model
        for job in jobs {
            if Task.isCancelled { break }
            guard CaseReadPermissionStore.live.isGranted(caseID: caseID, fingerprint: permitted.fingerprint) else { break }
            let resolved: SourceVersionByteResolver.Resolved
            do { resolved = try await resolver.resolve(sourceVersionID: job.version, at: Date()) } catch {
                KalsmritikoshLog.app.error("Page kinds: document bytes not available: \(error.localizedDescription, privacy: .public)")
                continue
            }
            defer { try? FileManager.default.removeItem(at: resolved.cleanupDirectory) }
            let isPDF = resolved.sourceType == .pdf
            guard isPDF || [.png, .jpg, .heic, .tiff, .webp].contains(resolved.sourceType),
                  let bytes = try? Data(contentsOf: resolved.snapshotURL, options: .mappedIfSafe) else { continue }
            let pages = job.pages
            let images = await Task.detached(priority: .utility) { ScanRescue.pageImages(bytes: bytes, isPDF: isPDF, pages: pages) }.value
            if Task.isCancelled { break }
            let batches = stride(from: 0, to: images.count, by: AIPageReadingPlan.pagesPerRequest).map {
                Array(images[$0..<min($0 + AIPageReadingPlan.pagesPerRequest, images.count)])
            }
            let fileName = resolved.identityURL.lastPathComponent
            let results = await CaseReadPermittedSet.$current.withValue(permitted) {
                await AdaptiveConcurrency.mapResults(batches, cap: min(4, AdaptiveConcurrency.aiCap())) { batch in
                    let readings = batch.map { job.readings[$0.page] ?? "" }
                    let reply = try await provider.classifyPageKinds(batch.map(\.image), fileName: fileName, readings: readings, clearance: clearance)
                    let labels = batch.map(\.image.label)
                    let kinds = MachineReadingRisk.parseKinds(reply, labels: labels)
                    let verdicts = MachineReadingRisk.parseVerdicts(reply, labels: labels)
                    for (item, reading) in zip(batch, readings) {
                        try Task.checkCancellation()
                        // A picture the reply does not answer is not stored: it stays to check, and is asked again next time.
                        guard let kind = kinds[item.image.label] else { continue }
                        try await risk.recordKind(sourceVersionID: job.version, partKey: job.object.uuidString, page: item.page,
                                                  kind: kind, model: model, imageSHA256: item.sha256)
                        // A4: the verdict on the Mac's reading, tied to the exact reading judged (its digest).
                        if let verdict = verdicts[item.image.label] {
                            let readingSHA = SHA256.hash(data: Data(reading.utf8)).map { String(format: "%02x", $0) }.joined()
                            try await risk.recordCheck(sourceVersionID: job.version, partKey: job.object.uuidString, page: item.page,
                                                       verdict: verdict, model: model, imageSHA256: item.sha256, readingSHA256: readingSHA)
                        }
                        stored.withLock { $0 += 1 }
                    }
                    BackgroundActivity.update(activity, done: done.withLock { $0 += batch.count; return $0 })
                    return kinds.count
                }
            }
            for case .failure(let error) in results where !(error is CancellationError) {
                KalsmritikoshLog.app.error("Page kinds: a batch failed (asked again next time): \(OnlineFailure.scrubbed(String(describing: error)), privacy: .public)")
            }
        }
        return stored.withLock { $0 }
    }
}
