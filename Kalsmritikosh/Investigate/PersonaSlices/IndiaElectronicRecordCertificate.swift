//
//  IndiaElectronicRecordCertificate.swift
//  Kalsmritikosh
//
//  Form standards §B2 (owner instructions 2026-12-12) — India: a worksheet for the certificate an electronic record
//  needs under section 63 of the Bharatiya Sakshya Adhiniyam, 2023 (the certificate in its Schedule), kept apart from
//  the privilege log.
//
//  Source read: the official text (India Code, Act 47 of 2023, Schedule) could NOT be read on 2026-12-13 — indiacode.nic.in
//  refused access (HTTP 403) and the e-Gazette copy failed its TLS check. So this worksheet carries ONLY the generic
//  structure the Form Standards Gap Audit of 2026-12-12 describes: Part A and Part B, each with who supplies it and who
//  signs it; the device or source details; the declarations as printed in the official form (copied in by the person —
//  the app does not supply their words); the hash value and algorithm; the enclosed hash report; the signatures. It is
//  labelled as such, edition-controlled (the structure's version and the date the source was tried), and a DRAFT until
//  its execution is recorded with evidence. A checksum, and the app's own export receipt (which verifies a different
//  operation — that the app's file is the one it issued), never make it executed.
//

import Foundation

public nonisolated struct BSACertificatePart: Codable, Sendable, Equatable {
    /// Who supplied the part's contents, and who signs it (the Schedule assigns each part to a different person).
    public var suppliedBy: String
    public var signedBy: String
    /// The device or source of the record, as the official form asks for it.
    public var deviceOrSource: String
    /// The declarations exactly as printed in the current official form (copied in by the person).
    public var declarationsAsPrinted: String
    public var hashAlgorithm: String
    public var hashValue: String
    /// Signature: the date and place as signed, and what evidences the signature (a scan of the signed page…). A typed
    /// name is not a signature.
    public var signedOn: String
    public var signedAt: String
    public var signatureEvidence: String
    public init() {
        suppliedBy = ""; signedBy = ""; deviceOrSource = ""; declarationsAsPrinted = ""; hashAlgorithm = ""; hashValue = ""
        signedOn = ""; signedAt = ""; signatureEvidence = ""
    }

    /// What the part still lacks before it can be signed / is signed.
    public var missing: [String] {
        var m: [String] = []
        func need(_ v: String, _ what: String) { if v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { m.append(what) } }
        need(suppliedBy, CaseContextText.text("bsa.field.suppliedBy", "who supplied it"))
        need(deviceOrSource, CaseContextText.text("bsa.field.device", "device or source details"))
        need(declarationsAsPrinted, CaseContextText.text("bsa.field.declarations", "the declarations as printed in the official form"))
        need(hashAlgorithm, CaseContextText.text("bsa.field.algorithm", "hash algorithm"))
        need(hashValue, CaseContextText.text("bsa.field.hash", "hash value"))
        need(signedBy, CaseContextText.text("bsa.field.signedBy", "who signs it"))
        need(signedOn, CaseContextText.text("bsa.field.signedOn", "date signed"))
        need(signedAt, CaseContextText.text("bsa.field.signedAt", "place signed"))
        need(signatureEvidence, CaseContextText.text("bsa.field.signature", "evidence of the signature"))
        return m
    }
}

public nonisolated struct BSAElectronicRecordCertificate: Codable, Sendable, Equatable, Identifiable {
    public enum Status: String, Codable, Sendable { case draft, executed }

    /// The structure's edition: bump when the worksheet's structure changes; the source line says what was read when.
    public static let structureVersion = "1"
    public static let sourceTried = "2026-12-13"

    public var id = UUID()
    /// The electronic record the certificate is for (as the person describes it).
    public var record: String
    public var partA = BSACertificatePart()
    public var partB = BSACertificatePart()
    /// The hash report enclosed with the certificate (its reference), and whether it is enclosed.
    public var hashReportEnclosed = false
    public var hashReportReference = ""
    /// The app's own export receipt for the file (a different operation; shown, never counted as the certificate).
    public var appExportReceipt: String?
    public private(set) var status: Status = .draft
    public private(set) var executionEvidence: String?
    public private(set) var executedRecordedBy: String?

    public init(record: String) { self.record = record }

    /// Everything still missing before the worksheet can be recorded as executed (both parts, the enclosed report).
    public var missing: [String] {
        var m = partA.missing.map { CaseContextText.text("bsa.partA", "Part A") + ": " + $0 }
        m += partB.missing.map { CaseContextText.text("bsa.partB", "Part B") + ": " + $0 }
        if !hashReportEnclosed || hashReportReference.trimmingCharacters(in: .whitespaces).isEmpty {
            m.append(CaseContextText.text("bsa.field.report", "the enclosed hash report"))
        }
        return m
    }

    /// Record that the certificate was executed — only with every part complete and the evidence of execution (the
    /// signed certificate as filed or served). A hash, or the app's export receipt, is not that evidence.
    public mutating func recordExecuted(evidence: String, by person: String) throws {
        let ev = evidence.trimmingCharacters(in: .whitespacesAndNewlines)
        let left = missing
        guard left.isEmpty else {
            throw PersonaWorkError.invalid(CaseContextText.text("bsa.notComplete", "The certificate is a draft until every part is complete and signed:") + " " + left.joined(separator: "; "))
        }
        let isReceipt = !ev.isEmpty && (ev == appExportReceipt || [partA.hashValue, partB.hashValue].contains(ev))
        guard !ev.isEmpty, !isReceipt else {
            throw PersonaWorkError.invalid(CaseContextText.text("bsa.noEvidence", "Record what shows the certificate was executed (the signed certificate as filed or served). A checksum or the app's export receipt is not that evidence."))
        }
        status = .executed; executionEvidence = ev; executedRecordedBy = person
    }

    public func markdown() -> String {
        var o = "# " + CaseContextText.text("bsa.title", "Electronic record certificate — worksheet") + "\n\n"
        let label = String(format: CaseContextText.text("bsa.label", "Worksheet based on the Bharatiya Sakshya Adhiniyam, 2023, section 63 and its Schedule (structure version %1$@; the official text could not be read when this worksheet was built on %2$@, so only the structure is given) — not reviewed by a practitioner; check the current official form before filing."), Self.structureVersion, Self.sourceTried)
        o += "_" + label + "_\n\n"
        let state = status == .executed ? CaseContextText.text("bsa.executed", "EXECUTED — evidence recorded") : CaseContextText.text("bsa.draft", "DRAFT — not executed")
        o += "**" + CaseContextText.text("bsa.status", "Status") + ":** " + state + "\n"
        if let e = executionEvidence { o += "- " + CaseContextText.text("bsa.evidence", "Evidence of execution") + ": " + e + (executedRecordedBy.map { " (" + $0 + ")" } ?? "") + "\n" }
        o += "- " + CaseContextText.text("bsa.record", "Electronic record") + ": " + record + "\n\n"
        o += part(CaseContextText.text("bsa.partA", "Part A"), partA) + part(CaseContextText.text("bsa.partB", "Part B"), partB)
        o += "## " + CaseContextText.text("bsa.field.report", "the enclosed hash report") + "\n"
        let enclosed = hashReportEnclosed ? CaseContextText.text("bsa.enclosed", "enclosed") : CaseContextText.text("bsa.notEnclosed", "not enclosed")
        o += "- " + enclosed + (hashReportReference.isEmpty ? "" : " — " + hashReportReference) + "\n"
        if let r = appExportReceipt {
            o += "\n_" + CaseContextText.text("bsa.receipt", "The app's export receipt (shown for reference) verifies that the app's file is the one it issued — a different operation; it is not this certificate and does not sign it.") + "_ " + r + "\n"
        }
        let left = missing
        if status == .draft, !left.isEmpty {
            o += "\n## " + CaseContextText.text("bsa.missing", "Still missing") + "\n" + left.map { "- " + $0 + "\n" }.joined()
        }
        return o
    }

    func part(_ title: String, _ p: BSACertificatePart) -> String {
        func v(_ s: String) -> String { s.trimmingCharacters(in: .whitespaces).isEmpty ? "—" : s }
        var o = "## " + title + "\n"
        o += "- " + CaseContextText.text("bsa.l.suppliedBy", "Supplied by") + ": " + v(p.suppliedBy) + "\n"
        o += "- " + CaseContextText.text("bsa.l.device", "Device or source") + ": " + v(p.deviceOrSource) + "\n"
        o += "- " + CaseContextText.text("bsa.l.declarations", "Declarations (as printed in the official form)") + ": " + v(p.declarationsAsPrinted) + "\n"
        o += "- " + CaseContextText.text("bsa.l.hash", "Hash") + ": " + v(p.hashAlgorithm) + " " + v(p.hashValue) + "\n"
        let signed = p.signatureEvidence.trimmingCharacters(in: .whitespaces).isEmpty
            ? CaseContextText.text("bsa.notSigned", "not signed") : CaseContextText.text("bsa.signed", "signed") + " — " + p.signatureEvidence
        o += "- " + CaseContextText.text("bsa.l.signedBy", "To be signed by") + ": " + v(p.signedBy) + " · " + signed + "\n"
        o += "- " + CaseContextText.text("bsa.l.when", "Date and place") + ": " + v(p.signedOn) + " · " + v(p.signedAt) + "\n\n"
        return o
    }
}

extension PrivilegeReview {
    /// The certificate worksheets, for an Indian matter only (another scheme has no such certificate here).
    public func certificateWorksheets() throws -> String {
        guard scheme == .indiaPilot else {
            throw PersonaWorkError.invalid(CaseContextText.text("bsa.notIndia", "The section 63 certificate worksheet applies to an Indian matter."))
        }
        let list = certificates ?? []
        guard !list.isEmpty else {
            throw PersonaWorkError.invalid(CaseContextText.text("bsa.none", "Add a certificate worksheet for the electronic record first."))
        }
        return list.map { $0.markdown() }.joined(separator: "\n---\n\n")
    }
}
