//
//  FactCheckCorrections.swift
//  Kalsmritikosh
//
//  Form standards §B6 (owner instructions 2026-12-12, Journalist) — after publication:
//  • every publication is kept as an exact revision (outlet, URL or edition, the time it was published, the channels, the
//    published text and its SHA-256); reopening the story never removes one;
//  • a correction, clarification, update or withdrawal is linked to the exact revision it corrects and records the
//    affected claim, the original and corrected wording, the grounds, the approving editor, the time and the channels —
//    only the kinds the outlet's own policy uses are accepted;
//  • three separate permissions: who may know a private source's identity, the public attribution the editor cleared,
//    and the content cleared for publication;
//  • the editor controls the attribution's phrasing and placement;
//  • the public package is checked for protected identities in the body, title, file name, attachments and metadata.
//

import Foundation

public nonisolated enum StoryCorrectionKind: String, Codable, Sendable, CaseIterable {
    case correction, clarification, update, withdrawal
    public var label: String {
        switch self {
        case .correction: return CaseContextText.text("jrn.kind.correction", "Correction")
        case .clarification: return CaseContextText.text("jrn.kind.clarification", "Clarification")
        case .update: return CaseContextText.text("jrn.kind.update", "Update")
        case .withdrawal: return CaseContextText.text("jrn.kind.withdrawal", "Withdrawal")
        }
    }
}

/// The outlet's own corrections policy: its name, version and the kinds of notice it uses.
public nonisolated struct StoryOutletPolicy: Codable, Sendable, Equatable {
    public var name: String
    public var version: String
    public var kinds: [StoryCorrectionKind]
    public init(name: String, version: String, kinds: [StoryCorrectionKind]) { self.name = name; self.version = version; self.kinds = kinds }
}

/// One publication of the story: the exact revision as it went out.
public nonisolated struct StoryPublication: Codable, Sendable, Equatable, Identifiable {
    public var id = UUID()
    public let revision: Int
    public let outlet: String
    /// The URL, or the print edition and page.
    public let location: String
    /// When it was published, as stated by the outlet.
    public let publishedAt: String
    public let channels: [String]
    /// The published text, exactly, and its SHA-256.
    public let text: String
    public let sha256: String
    public let recordedBy: String
}

public nonisolated struct StoryCorrection: Codable, Sendable, Equatable, Identifiable {
    public var id = UUID()
    public let kind: StoryCorrectionKind
    /// The exact published revision it corrects.
    public let publicationID: UUID
    public let claimID: UUID?
    public let originalWording: String
    /// Nil for a withdrawal.
    public let correctedWording: String?
    public let grounds: String
    public let approvedBy: String
    public let correctedAt: String
    public let channels: [String]
    public let recordedBy: String
}

/// A permission granted by a named person (who, when, on what basis).
public nonisolated struct StoryGrant: Codable, Sendable, Equatable {
    public let grantedBy: String
    public let basis: String
    public init(grantedBy: String, basis: String) { self.grantedBy = grantedBy; self.basis = basis }
}

/// Three separate permissions, kept apart.
public nonisolated struct StoryPermissions: Codable, Sendable, Equatable {
    /// Source → the people who may know the private identity (internal only).
    public var identityKnownTo: [UUID: [String]] = [:]
    /// Source → the public attribution the editor cleared.
    public var attribution: [UUID: StoryGrant] = [:]
    /// Paragraph → cleared for publication.
    public var publishable: [UUID: StoryGrant] = [:]
    public init() {}
}

public nonisolated enum StoryAttributionPlacement: String, Codable, Sendable, CaseIterable {
    case afterParagraph, endOfStory
    public var label: String {
        switch self {
        case .afterParagraph: return CaseContextText.text("jrn.place.after", "After each paragraph")
        case .endOfStory: return CaseContextText.text("jrn.place.end", "At the end of the story")
        }
    }
}

/// The editor's attribution: wording per source (printed exactly) and where it goes.
public nonisolated struct StoryAttributionStyle: Codable, Sendable, Equatable {
    public var placement: StoryAttributionPlacement = .afterParagraph
    public var phrasing: [UUID: String] = [:]
    public init() {}
}

/// A file published with the story (photo, document) and its own metadata.
public nonisolated struct StoryAttachment: Codable, Sendable, Equatable, Identifiable {
    public var id = UUID()
    public var filename: String
    public var caption: String
    public var metadata: [String: String]
    public init(filename: String, caption: String, metadata: [String: String] = [:]) {
        self.filename = filename; self.caption = caption; self.metadata = metadata
    }
}

nonisolated public extension FactCheckStory {
    var publicationHistory: [StoryPublication] { publications ?? [] }
    var correctionHistory: [StoryCorrection] { corrections ?? [] }
    var isWithdrawn: Bool { correctionHistory.contains { $0.kind == .withdrawal } }

    private static func blank(_ s: String) -> Bool { s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Record a publication: the approved public copy as it went out, kept as revision n.
    mutating func recordPublication(outlet: String, location: String, publishedAt: String, channels: [String], by: String) throws {
        guard ![outlet, location, publishedAt, by].contains(where: Self.blank), !channels.isEmpty else {
            throw PersonaWorkError.invalid(CaseContextText.text("jrn.pub.needed", "Give the outlet, the URL or edition, the publication time and the channels."))
        }
        let text = try publicCopy()
        let p = StoryPublication(revision: publicationHistory.count + 1, outlet: outlet, location: location, publishedAt: publishedAt, channels: channels,
                                 text: text, sha256: StudioRecordRepository.sha256(Data(text.utf8)), recordedBy: by)
        publications = publicationHistory + [p]
    }

    /// Reopen after publication: the approval is returned; every publication stays.
    mutating func reopen(reason: String, by: String) throws {
        guard !Self.blank(reason) else { throw PersonaWorkError.reasonRequired }
        record(PersonaDecision(kind: .returnedForRevision, decidedBy: by, recordedBy: by, reason: reason))
    }

    /// Replace a paragraph's wording (its claims stay linked).
    mutating func revise(paragraph id: UUID, text: String) throws {
        guard let i = paragraphs.firstIndex(where: { $0.id == id }) else { throw PersonaWorkError.notFound }
        paragraphs[i] = StoryParagraph(id: id, text: text, claimIDs: paragraphs[i].claimIDs)
    }

    /// Record a correction (or clarification, update, withdrawal) of one published revision. The story must be reopened;
    /// the outlet's policy must use that kind; the original wording must be in that revision; a correction's new wording
    /// replaces the original in the paragraphs and the claim.
    mutating func addCorrection(_ kind: StoryCorrectionKind, publication: UUID, claim: UUID?, original: String, corrected: String?, grounds: String,
                                approvedBy: String, correctedAt: String, channels: [String], by: String) throws {
        guard let policy = outletPolicy else {
            throw PersonaWorkError.invalid(CaseContextText.text("jrn.corr.noPolicy", "Record the outlet's corrections policy first."))
        }
        guard policy.kinds.contains(kind) else {
            throw PersonaWorkError.invalid(String(format: CaseContextText.text("jrn.corr.notInPolicy", "The outlet's policy (%@) does not use this kind of notice."), policy.name))
        }
        guard !isApproved else { throw PersonaWorkError.invalid(CaseContextText.text("jrn.corr.reopen", "Reopen the story before correcting it.")) }
        guard let pub = publicationHistory.first(where: { $0.id == publication }) else { throw PersonaWorkError.notFound }
        guard !Self.blank(original), pub.text.contains(original) else {
            throw PersonaWorkError.invalid(CaseContextText.text("jrn.corr.notInRevision", "The original wording is not in that published revision."))
        }
        let newWording = corrected.flatMap { Self.blank($0) ? nil : $0 }
        guard kind == .withdrawal || newWording != nil else {
            throw PersonaWorkError.invalid(CaseContextText.text("jrn.corr.wording", "Give the corrected wording."))
        }
        guard ![grounds, approvedBy, correctedAt, by].contains(where: Self.blank), !channels.isEmpty else {
            throw PersonaWorkError.invalid(CaseContextText.text("jrn.corr.needed", "Give the grounds, the approving editor, the correction time and the channels."))
        }
        if let newWording {
            for i in paragraphs.indices where paragraphs[i].text.contains(original) {
                paragraphs[i] = StoryParagraph(id: paragraphs[i].id, text: paragraphs[i].text.replacingOccurrences(of: original, with: newWording),
                                               claimIDs: paragraphs[i].claimIDs)
            }
            if let claim, let i = claims.firstIndex(where: { $0.id == claim }) {
                claims[i] = StoryClaim(id: claims[i].id, wording: newWording, status: claims[i].status, sourceIDs: claims[i].sourceIDs)
            }
        }
        let c = StoryCorrection(kind: kind, publicationID: publication, claimID: claim, originalWording: original, correctedWording: newWording,
                                grounds: grounds, approvedBy: approvedBy, correctedAt: correctedAt, channels: channels, recordedBy: by)
        corrections = correctionHistory + [c]
    }

    /// What the public copy may not carry yet under the recorded permissions (empty: nothing). Without recorded
    /// permissions (a story saved before §B6) nothing extra is required.
    var permissionGaps: [String] {
        guard let p = permissions else { return [] }
        var out: [String] = []
        for (n, para) in paragraphs.enumerated() where p.publishable[para.id] == nil {
            out.append(String(format: CaseContextText.text("jrn.perm.content", "Paragraph %lld is not cleared for publication"), n + 1))
        }
        let used = Set(claims.flatMap(\.sourceIDs))
        for s in sources where used.contains(s.id) && s.permission != .onRecord && p.attribution[s.id] == nil {
            out.append(String(format: CaseContextText.text("jrn.perm.attribution", "The attribution “%@” is not cleared"), s.publicAttribution))
        }
        return out
    }

    /// The attribution of one source as printed: the editor's phrasing exactly, else "According to …".
    func attributionText(_ s: StorySource) -> String {
        if let p = attributionStyle?.phrasing[s.id], !Self.blank(p) { return p }
        let who = s.permission == .onRecord ? s.identity : s.publicAttribution
        return CaseContextText.text("slice.jrn.according", "According to") + " " + who
    }

    /// Every protected identity found in the outgoing package: body, title, file name, attachments (name, caption,
    /// metadata) and the document's metadata. Empty: clean.
    func packageLeaks(body: String, filename: String?, metadata: [String: String]) -> [String] {
        let terms = privateIdentities
        let v = RedactionVerifier()
        var parts: [(String, String)] = [(CaseContextText.text("jrn.part.title", "title"), title), (CaseContextText.text("jrn.part.body", "body"), body)]
        if let filename { parts.append((CaseContextText.text("jrn.part.filename", "file name"), filename)) }
        for a in attachments ?? [] {
            parts.append((CaseContextText.text("jrn.part.attachment", "attachment") + " " + a.filename, a.filename + "\n" + a.caption))
            for (k, val) in a.metadata.sorted(by: { $0.key < $1.key }) {
                parts.append((CaseContextText.text("jrn.part.attachment", "attachment") + " " + a.filename + " · " + k, val))
            }
        }
        for (k, val) in metadata.sorted(by: { $0.key < $1.key }) { parts.append((CaseContextText.text("jrn.part.metadata", "metadata") + " " + k, val)) }
        return parts.filter { !v.leaks(in: $0.1, protectedTerms: terms, artifact: $0.0).isEmpty }.map(\.0)
    }

    /// The public notice of every correction: linked to the exact revision, with the original and corrected wording, the
    /// grounds, the approving editor, the time and the channels. Refused until approved, without corrections, or when it
    /// would name a protected source.
    func correctionNotice() throws -> String {
        guard isApproved else { throw PersonaWorkError.invalid(CaseContextText.text("slice.jrn.notApproved", "The public copy needs the editor's approval first.")) }
        guard !correctionHistory.isEmpty else { throw PersonaWorkError.invalid(CaseContextText.text("jrn.corr.none", "No correction is recorded.")) }
        var o = "# " + CaseContextText.text("jrn.notice.title", "Corrections and clarifications") + " — \(title)\n\n"
        if let p = outletPolicy { o += "_" + String(format: CaseContextText.text("jrn.notice.policy", "Under the outlet's policy: %1$@ (version %2$@)."), p.name, p.version) + "_\n\n" }
        for c in correctionHistory {
            o += "## \(c.kind.label) — \(c.correctedAt)\n\n"
            if let pub = publicationHistory.first(where: { $0.id == c.publicationID }) {
                o += "- " + String(format: CaseContextText.text("jrn.notice.of", "Of: %1$@, %2$@, published %3$@ (revision %4$lld)"), pub.outlet, pub.location, pub.publishedAt, pub.revision) + "\n"
            }
            o += "- " + CaseContextText.text("jrn.notice.original", "It said") + ": “\(c.originalWording)”\n"
            if let w = c.correctedWording { o += "- " + CaseContextText.text("jrn.notice.corrected", "It now says") + ": “\(w)”\n" }
            else { o += "- " + CaseContextText.text("jrn.notice.withdrawn", "The story has been withdrawn.") + "\n" }
            o += "- " + CaseContextText.text("jrn.notice.grounds", "Grounds") + ": \(c.grounds)\n"
            o += "- " + CaseContextText.text("jrn.notice.approved", "Approved by the editor") + ": \(c.approvedBy)\n"
            o += "- " + CaseContextText.text("jrn.notice.channels", "Channels") + ": " + c.channels.joined(separator: ", ") + "\n\n"
        }
        guard packageLeaks(body: o, filename: nil, metadata: [:]).isEmpty else {
            throw PersonaWorkError.invalid(CaseContextText.text("slice.jrn.leak", "The public copy names a protected source; it was not filed."))
        }
        return o
    }

    /// The publication history (internal): each revision with its digest, every correction linked to its revision.
    func publicationRecord() -> String {
        var o = "# " + CaseContextText.text("jrn.history.title", "Publication history (internal)") + " — \(title)\n\n"
        for p in publicationHistory {
            o += "- " + String(format: CaseContextText.text("jrn.history.rev", "Revision %1$lld: %2$@, %3$@, published %4$@; channels %5$@; recorded by %6$@; SHA-256 %7$@"),
                               p.revision, p.outlet, p.location, p.publishedAt, p.channels.joined(separator: ", "), p.recordedBy, p.sha256) + "\n"
        }
        for c in correctionHistory {
            let rev = publicationHistory.first { $0.id == c.publicationID }?.revision ?? 0
            o += "- \(c.kind.label) (" + String(format: CaseContextText.text("jrn.history.ofRev", "of revision %lld"), rev) + "), \(c.correctedAt): “\(c.originalWording)” → “\(c.correctedWording ?? "—")”\n"
        }
        return o
    }
}
