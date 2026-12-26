//
//  AppState+EvidenceLanguage.swift
//  Kalsmritikosh
//
//  Gap review 2026-12-12 E08 — the language status of each of a case's sources (EvidenceLanguage), read from the case's
//  authorised sources: a sample of each document's stored text, its name, the person's confirmation, the languages this Mac
//  reads the case's scans in and the language it transcribes the case's recordings in (the case's country language first). Read-only; nothing is sent anywhere.
//

import Foundation
import os

extension AppState {
    func caseLanguageStatuses(caseID: UUID, coverage: CaseCoverageReadout? = nil) async -> [SourceLanguageStatus] {
        guard let answers = investigationAnswers, let objects, let files = caseFiles else { return [] }
        do {
            let versions = Set(try await answers.scopeContext(caseID: caseID).scope.authorizedSourceVersionIDs)
            let byObject = try await objects.sourceVersionsByObject(inSourceVersionIDs: versions)
            var objectOf: [UUID: UUID] = [:]
            for (object, vs) in byObject { for v in vs where objectOf[v] == nil { objectOf[v] = object } }
            let samples = try await objects.languageSamples(ids: Set(byObject.keys))
            let labels = try await files.file.sourceLabels(Array(versions))
            // D2/D8 — the languages this case's scans and recordings are read in: its country's language first, then this
            // Mac's (and, for scans, English and the confirmed ones), as "Add documents…" reads them.
            var caseLanguages: [String] = []
            if let database { caseLanguages = await CaseDocumentAdder.readingLanguages(database: database, caseID: caseID) }
            let (ocr, speech) = ReadingLanguages.$caseLanguages.withValue(caseLanguages) { () -> ([String], String) in
                (VisionOCR.defaultLanguages, SpeechTranscriber.languageCode)
            }
            var notRead: [UUID: String] = [:]
            for e in coverage?.entries ?? [] { if let v = e.sourceVersionID, let r = e.reason { notRead[v] = r } }
            return versions.sorted { (labels[$0] ?? "") < (labels[$1] ?? "") }.map { v in
                let name = labels[v] ?? "Source \(v.uuidString.prefix(8))"
                return EvidenceLanguage.status(name: name, sourceVersionID: v, sample: objectOf[v].flatMap { samples[$0] } ?? "",
                                               kind: EvidenceLanguage.kind(forName: name), ocrLanguages: ocr, speechLanguage: speech,
                                               confirmed: EvidenceLanguageStore.confirmed(v), notReadReason: notRead[v])
            }
        } catch {
            KalsmritikoshLog.app.error("Evidence languages unavailable: \(String(describing: error), privacy: .public)")
            return []
        }
    }
}
