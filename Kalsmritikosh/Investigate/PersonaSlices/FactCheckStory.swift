//
//  FactCheckStory.swift
//  Kalsmritikosh
//
//  CS5 slice 6 (Deep Engineering §5, Journalist) — the fact-check memo's stages (story, claims, reply, memo) gain an
//  in-context path: a new reply leads to the paragraphs it affects and each paragraph's claims with their own
//  verification states. Original wording, attribution and source permissions are kept. Two versions are filed: the
//  internal memo and the approved public copy; the public copy is checked for any private source identity and refused
//  when one is present.
//

import Foundation

public nonisolated enum SourcePermission: String, Codable, Sendable {
    case onRecord, background, confidential
    public var label: String {
        switch self {
        case .onRecord: return CaseContextText.text("slice.jrn.onRecord", "On the record")
        case .background: return CaseContextText.text("slice.jrn.background", "Background — not named")
        case .confidential: return CaseContextText.text("slice.jrn.confidential", "Confidential source — identity protected")
        }
    }
}

public nonisolated struct StorySource: Codable, Sendable, Equatable, Identifiable {
    public var id = UUID()
    public let identity: String
    /// How the public copy may attribute (e.g. "a former employee"); the identity itself only when on the record.
    public let publicAttribution: String
    public let permission: SourcePermission
}

public nonisolated struct StoryClaim: Codable, Sendable, Equatable, Identifiable {
    public var id = UUID()
    /// The claim in the story's original wording.
    public let wording: String
    public var status: ClaimVerification?
    public var sourceIDs: [UUID]
}

public nonisolated struct StoryParagraph: Codable, Sendable, Equatable, Identifiable {
    public var id = UUID()
    public let text: String
    public let claimIDs: [UUID]
}

public nonisolated struct StoryReply: Codable, Sendable, Equatable, Identifiable {
    public var id = UUID()
    public let from: String
    /// The reply's own words, verbatim.
    public let verbatim: String
    public let claimIDs: [UUID]
    public let receivedOn: String
}

public nonisolated struct FactCheckStory: PersonaCaseWork, Equatable {
    public static let studio = "cs5.jrn.factCheck"
    public static let personaID = "com.kalsmritikosh.persona.journalist"
    public static let jobID = "jrn.fact-verification"
    public var id = UUID()
    public let caseID: UUID
    public var title: String
    public var paragraphs: [StoryParagraph]
    public var claims: [StoryClaim]
    public var sources: [StorySource]
    public var replies: [StoryReply]
    public var decisions: [PersonaDecision]

    public init(caseID: UUID, title: String, paragraphs: [StoryParagraph], claims: [StoryClaim], sources: [StorySource]) {
        self.caseID = caseID; self.title = title; self.paragraphs = paragraphs; self.claims = claims; self.sources = sources
        self.replies = []; self.decisions = []
    }

    /// The paragraphs a reply affects, each with its claims' individual verification states.
    public func affected(by replyID: UUID) -> [(paragraph: StoryParagraph, claims: [StoryClaim])] {
        guard let r = replies.first(where: { $0.id == replyID }) else { return [] }
        let touched = Set(r.claimIDs)
        return paragraphs.filter { !touched.isDisjoint(with: $0.claimIDs) }.map { p in (p, claims.filter { p.claimIDs.contains($0.id) }) }
    }

    /// Re-verify one claim after a reply (its own state; the other claims of the paragraph keep theirs).
    public mutating func setStatus(claim id: UUID, _ s: ClaimVerification) throws {
        guard let i = claims.firstIndex(where: { $0.id == id }) else { throw PersonaWorkError.notFound }
        claims[i].status = s
    }

    /// The protected identities (anything not on the record).
    public var privateIdentities: [String] { sources.filter { $0.permission != .onRecord }.map(\.identity) }

    /// The internal memo: every claim, its state, its sources by identity and permission, and the replies verbatim.
    public func internalMemo() -> String {
        var o = "# " + CaseContextText.text("slice.jrn.memo", "Fact-check memo (internal)") + " — \(title)\n\n"
        for p in paragraphs {
            o += "> \(p.text)\n\n"
            for c in claims where p.claimIDs.contains(c.id) {
                o += "- “\(c.wording)” — " + (c.status?.label ?? CaseContextText.text("slice.jrn.unchecked", "not yet checked")) + "\n"
                for s in sources where c.sourceIDs.contains(s.id) { o += "  - \(s.identity) · \(s.permission.label)\n" }
            }
            o += "\n"
        }
        if !replies.isEmpty {
            o += "## " + CaseContextText.text("slice.jrn.replies", "Replies") + "\n"
            for r in replies { o += "- \(r.from), \(r.receivedOn): “\(r.verbatim)”\n" }
        }
        return o + PersonaSliceText.decisions(decisions)
    }

    /// The public copy: the paragraphs as approved, attribution in its public form; never a private identity.
    /// Refused until approved, and refused when a private identity would appear.
    public func publicCopy() throws -> String {
        guard isApproved else { throw PersonaWorkError.invalid(CaseContextText.text("slice.jrn.notApproved", "The public copy needs the editor's approval first.")) }
        var o = "# \(title)\n\n"
        for p in paragraphs {
            o += p.text + "\n"
            let attributions = sources.filter { s in claims.contains { p.claimIDs.contains($0.id) && $0.sourceIDs.contains(s.id) } }
                .map { $0.permission == .onRecord ? $0.identity : $0.publicAttribution }
            if !attributions.isEmpty { o += "_" + CaseContextText.text("slice.jrn.according", "According to") + " " + attributions.joined(separator: "; ") + "_\n" }
            o += "\n"
        }
        let leaks = RedactionVerifier().leaks(in: o, protectedTerms: privateIdentities, artifact: "public copy")
        guard leaks.isEmpty else {
            throw PersonaWorkError.invalid(CaseContextText.text("slice.jrn.leak", "The public copy names a protected source; it was not filed."))
        }
        return o
    }
}
