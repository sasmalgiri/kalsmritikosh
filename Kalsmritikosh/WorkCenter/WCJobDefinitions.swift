//
//  WCJobDefinitions.swift
//  Kalsmritikosh
//
//  CS1 (owner instructions 2026-12-10, Deep Engineering §1) — the EXPLICIT
//  Work Center definition of every launchable persona job, and the one place
//  it is turned into a runnable WCWorkflowDefinition.
//
//  A definition carries the job's stable ID, its documentation ID, a stable ID
//  per operation, typed input keys, destination raw values, allowed choice IDs
//  (stored values; display text separate), gates by operation ID (the
//  dependencies), completion evidence, and a translation key for every string
//  the person reads. Structure NEVER depends on display text: resolving the
//  same revision with any language gives the same operation IDs, field types,
//  gate operands and destinations (WCJobDefinitionTests proves it for every job).
//
//  Revisions: a job keeps every revision a recorded run may be pinned to. A run
//  opens on its own revision in its original order; WCStepMapping decides
//  whether its recorded steps can follow their operation IDs into a newer
//  revision, or whether the old run must stay as it is and a separately
//  recorded new run be offered.
//

import Foundation
import os

// MARK: - Display text

/// A display string: its stable translation key and the English default.
public nonisolated struct WCText: Equatable, Sendable, Decodable {
    public let key: String
    public let english: String

    public init(key: String, english: String) { self.key = key; self.english = english }

    public init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        key = try c.decode(String.self)
        english = try c.decode(String.self)
    }
}

/// Where display text comes from. The app reads the `WorkCenterJobs` string
/// table (CS3 adds the other interface languages to it; until then every key
/// falls back to its English default). Tests substitute other sources to prove
/// that no structure depends on the text.
public nonisolated struct WCTextSource: Sendable {
    /// The string table holding the Work Center's job text.
    public static let table = "WorkCenterJobs"

    public let lookup: @Sendable (_ key: String, _ english: String) -> String

    public init(lookup: @escaping @Sendable (_ key: String, _ english: String) -> String) {
        self.lookup = lookup
    }

    /// The app's localized text (English defaults until a translation exists).
    public static let bundle = WCTextSource { key, english in
        // An empty English default stays empty (Bundle would otherwise return the key) — L10n.table keeps that rule.
        // CS3: L10n.bundle is the main bundle in the app (it follows the interface language); renders and tests may speak
        // another language through it.
        L10n.table(WCTextSource.table, key, english)
    }

    /// The English defaults, untouched.
    public static let english = WCTextSource { _, english in english }

    public func callAsFunction(_ text: WCText) -> String { lookup(text.key, text.english) }

    /// The local words for a checkbox's two stored values.
    public var yes: String { lookup("wc.choice.yes", "Yes") }
    public var no: String { lookup("wc.choice.no", "No") }
}

// MARK: - The explicit definition

public nonisolated struct WCJobDefinitionSpec: Equatable, Sendable, Decodable {
    /// The stable persona job id ("inv.case-intake").
    public let jobID: String
    /// The persona application id.
    public let personaID: String
    /// The JobDocumentation row ("INV-01"), or nil when the job has none.
    public let documentationID: String?
    public let currentRevision: Int
    /// Every revision a recorded run may be pinned to, oldest first.
    public let revisions: [WCJobRevisionSpec]

    enum CodingKeys: String, CodingKey {
        case jobID = "job", personaID, documentationID, currentRevision, revisions
    }

    public func revision(_ n: Int) -> WCJobRevisionSpec? { revisions.first { $0.revision == n } }
}

public nonisolated struct WCJobRevisionSpec: Equatable, Sendable, Decodable {
    public let revision: Int
    public let name: WCText
    public let persona: WCText
    public let purpose: WCText
    public let completion: WCCompletionEvidence
    public let operations: [WCOperationSpec]
    /// Why this revision replaced the previous one (recorded corrections only).
    public let correction: String?
}

public nonisolated struct WCOperationSpec: Equatable, Sendable, Decodable {
    /// The stable operation id ("inv.case-intake.scope").
    public let id: String
    public let key: String
    public let title: WCText
    public let hint: WCText
    /// A RootView Destination rawValue, or nil (record-only step).
    public let destination: String?
    /// The document-type code this step posts, or nil.
    public let posts: String?
    public let fields: [WCFieldSpec]
    public let gates: [WCGateSpec]

    /// The operations this step depends on (its operationConfirmed gates).
    public var dependencies: [String] {
        gates.filter { $0.rule == .operationConfirmed }.map(\.operation)
    }
}

public nonisolated struct WCFieldSpec: Equatable, Sendable, Decodable {
    /// The stable input key the value is stored under.
    public let key: String
    /// The input's explicit type (never inferred from its label).
    public let type: WCField.Kind
    public let label: WCText
    public let help: WCText
    public let placeholder: WCText?
    public let required: Bool
    public let choices: [WCChoiceSpec]
    /// The stored value (choice ID, or "Yes") the step requires before it confirms.
    public let mustEqual: String?

    enum CodingKeys: String, CodingKey { case key, type, label, help, placeholder, required, choices, mustEqual }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decode(String.self, forKey: .key)
        type = try c.decode(WCField.Kind.self, forKey: .type)   // an unknown type is an error, never "text"
        label = try c.decode(WCText.self, forKey: .label)
        help = try c.decode(WCText.self, forKey: .help)
        placeholder = try c.decodeIfPresent(WCText.self, forKey: .placeholder)
        required = try c.decodeIfPresent(Bool.self, forKey: .required) ?? false
        choices = try c.decodeIfPresent([WCChoiceSpec].self, forKey: .choices) ?? []
        mustEqual = try c.decodeIfPresent(String.self, forKey: .mustEqual)
    }
}

public nonisolated struct WCChoiceSpec: Equatable, Sendable, Decodable {
    /// The stable stored value.
    public let id: String
    public let label: WCText
    /// Values recorded before stable IDs existed that denote this choice.
    public let legacy: [String]

    enum CodingKeys: String, CodingKey { case id, label, legacy }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        label = try c.decode(WCText.self, forKey: .label)
        legacy = try c.decodeIfPresent([String].self, forKey: .legacy) ?? []
    }
}

public nonisolated struct WCGateSpec: Equatable, Sendable, Decodable {
    public enum Rule: String, Equatable, Sendable, Decodable { case operationConfirmed, fieldPresent, fieldEquals }
    public let rule: Rule
    /// The operation the gate looks at (by stable id, so reordering keeps it right).
    public let operation: String
    public let key: String?
    /// The stored value a fieldEquals gate requires.
    public let value: String?
    public let reason: WCText
}

// MARK: - Catalogue

public nonisolated enum WCJobDefinitions {

    private struct Payload: Decodable {
        let format: Int
        let jobs: [WCJobDefinitionSpec]
    }

    /// Every explicit definition, by job id (parsed once).
    public static let byJobID: [String: WCJobDefinitionSpec] = {
        guard let data = WCJobDefinitionsData.json.data(using: .utf8) else {
            KalsmritikoshLog.workflow.error("Work Center: the job definitions are not UTF-8")
            return [:]
        }
        do {
            let payload = try JSONDecoder().decode(Payload.self, from: data)
            return Dictionary(payload.jobs.map { ($0.jobID, $0) }, uniquingKeysWith: { first, _ in first })
        } catch {
            KalsmritikoshLog.workflow.error("Work Center: the job definitions could not be read: \(String(describing: error), privacy: .public)")
            return [:]
        }
    }()

    public static func spec(forJobID jobID: String) -> WCJobDefinitionSpec? { byJobID[jobID] }

    /// Resolve one revision into a runnable definition. Structure (sequence,
    /// operation IDs, keys, types, required flags, choice IDs, gates and their
    /// operands, destinations, posted types) comes only from the spec; `text`
    /// supplies nothing but the words the person reads.
    public static func resolve(_ spec: WCJobDefinitionSpec, revision: Int,
                               text: WCTextSource = .bundle) -> WCWorkflowDefinition? {
        guard let rev = spec.revision(revision) else { return nil }
        var seqOf: [String: Int] = [:]
        for (i, op) in rev.operations.enumerated() { seqOf[op.id] = i + 1 }
        var ops: [WCOperation] = []
        for (i, op) in rev.operations.enumerated() {
            var fields: [WCField] = []
            for f in op.fields {
                let choices = f.choices.map { WCChoice(id: $0.id, label: text($0.label), legacyValues: $0.legacy) }
                fields.append(WCField(
                    key: f.key, label: text(f.label), kind: f.type, help: text(f.help),
                    placeholder: f.placeholder.map { text($0) } ?? "", required: f.required,
                    options: choices.map(\.label), mustEqual: f.mustEqual, choices: choices))
            }
            var gates: [WCGate] = []
            for g in op.gates {
                guard let seq = seqOf[g.operation] else {
                    KalsmritikoshLog.workflow.error("Work Center: \(op.id, privacy: .public) gates on unknown step \(g.operation, privacy: .public)")
                    return nil
                }
                switch g.rule {
                case .operationConfirmed:
                    gates.append(WCGate(rule: .operationConfirmed(seq: seq), reason: text(g.reason)))
                case .fieldPresent:
                    gates.append(WCGate(rule: .fieldPresent(seq: seq, key: g.key ?? ""), reason: text(g.reason)))
                case .fieldEquals:
                    let value = g.value ?? ""
                    // The legacy values of the choice the gate names (English option text recorded before CS1).
                    let target = rev.operations.first { $0.id == g.operation }?.fields.first { $0.key == g.key }
                    let legacy = target?.choices.first { $0.id == value }?.legacy ?? []
                    gates.append(WCGate(rule: .fieldEquals(seq: seq, key: g.key ?? "", value: value),
                                        reason: text(g.reason), equivalentValues: legacy))
                }
            }
            ops.append(WCOperation(
                seq: i + 1, key: op.key, title: text(op.title), hint: text(op.hint),
                postsDocType: op.posts, launchesSurface: op.destination,
                fields: fields, gates: gates, operationID: op.id))
        }
        return WCWorkflowDefinition(
            defID: WCJobWorkflowFactory.defID(forJobKey: spec.jobID),
            name: text(rev.name), persona: text(rev.persona), purpose: text(rev.purpose),
            operations: ops, revision: rev.revision, jobID: spec.jobID, personaID: spec.personaID,
            documentationID: spec.documentationID, completion: rev.completion)
    }

    /// Every translation key a revision uses, with its English default.
    public static func translationKeys(_ rev: WCJobRevisionSpec) -> [WCText] {
        var out = [rev.name, rev.persona, rev.purpose]
        for op in rev.operations {
            out += [op.title, op.hint]
            for f in op.fields {
                out += [f.label, f.help]
                if let p = f.placeholder { out.append(p) }
                out += f.choices.map(\.label)
            }
            out += op.gates.map(\.reason)
        }
        return out
    }
}

// MARK: - Step identity across revisions

/// Whether a recorded run can follow its operation IDs from the revision it was
/// started on to another revision. Confirmations follow the operation, never
/// the ordinal: a step that moved keeps its confirmation, a new step at the
/// same position gets none. Anything that cannot be matched unambiguously
/// leaves the run on its own revision (reopened in its original order) and a
/// separately recorded new run is offered instead.
public nonisolated enum WCStepMapping {

    public enum Plan: Equatable, Sendable {
        /// The run already follows this revision.
        case same
        /// Every recorded step has exactly one counterpart: old seq → new seq.
        case carry([Int: Int])
        /// No safe correspondence; the reasons, in plain words.
        case ambiguous([String])
    }

    /// `recorded` = the steps with anything saved (fields, notes, attachments);
    /// `confirmed` = the confirmed steps; `finished` = the run is complete.
    public static func plan(from old: WCWorkflowDefinition, to new: WCWorkflowDefinition,
                            recorded: Set<Int>, confirmed: Set<Int>, finished: Bool,
                            text: WCTextSource = .bundle) -> Plan {
        guard old.defID == new.defID else {
            return .ambiguous([text.lookup("wc.mapping.otherJob", "The steps belong to a different job.")])
        }
        guard old.revision != new.revision else { return .same }
        if finished {
            return .ambiguous([text.lookup("wc.mapping.finished",
                "This run is finished. Its record stays exactly as it was; start a new run to follow the new steps.")])
        }
        var reasons: [String] = []
        var map: [Int: Int] = [:]
        let involved = recorded.union(confirmed)
        for op in old.operations where involved.contains(op.seq) {
            guard let id = op.operationID else {
                reasons.append(String(format: text.lookup("wc.mapping.noIdentity", "“%@” has no stable identity."), op.title))
                continue
            }
            let matches = new.operations.filter { $0.operationID == id }
            guard matches.count == 1, let target = matches.first else {
                reasons.append(String(format: text.lookup("wc.mapping.removed",
                    "“%@” is not one step in the new version."), op.title))
                continue
            }
            if confirmed.contains(op.seq), fingerprint(op) != fingerprint(target) {
                reasons.append(String(format: text.lookup("wc.mapping.changed",
                    "“%@” records different information in the new version."), op.title))
                continue
            }
            map[op.seq] = target.seq
        }
        // A confirmed step's prerequisites in the new version must themselves be
        // confirmed steps carried over — a new step placed before confirmed work
        // would leave that confirmation resting on a step nobody did.
        let carriedConfirmed = Set(confirmed.compactMap { map[$0] })
        for op in new.operations where carriedConfirmed.contains(op.seq) {
            for gate in op.gates {
                if case .operationConfirmed(let seq) = gate.rule, !carriedConfirmed.contains(seq) {
                    let before = new.operations.first { $0.seq == seq }?.title ?? "\(seq)"
                    reasons.append(String(format: text.lookup("wc.mapping.newBefore",
                        "The new step “%@” comes before work already confirmed."), before))
                }
            }
        }
        return reasons.isEmpty ? .carry(map) : .ambiguous(reasons)
    }

    /// What a step records and posts — the parts a confirmation rests on.
    static func fingerprint(_ op: WCOperation) -> String {
        let fields = op.fields.map { f in
            "\(f.key):\(f.kind.rawValue):\(f.required):\(f.mustEqual ?? "-"):\(f.choiceList.map(\.id).joined(separator: "|"))"
        }
        return "\(op.postsDocType ?? "-")#" + fields.joined(separator: ";")
    }

    /// Re-key step values recorded against `old` onto `new` by operation id
    /// (a saved variant applied to a newer revision). Values of a step with no
    /// single counterpart are dropped, never moved to another step's number.
    public static func remapValues(_ values: [Int: [String: String]], from old: WCWorkflowDefinition,
                                   to new: WCWorkflowDefinition) -> [Int: [String: String]] {
        guard old.revision != new.revision || old.defID != new.defID else { return values }
        var out: [Int: [String: String]] = [:]
        for (seq, v) in values {
            guard let id = old.operations.first(where: { $0.seq == seq })?.operationID else { continue }
            let matches = new.operations.filter { $0.operationID == id }
            if matches.count == 1, let target = matches.first { out[target.seq] = v }
        }
        return out
    }

    /// seq → operation id of a definition (the run's recorded mapping).
    public static func sequenceMap(_ def: WCWorkflowDefinition) -> [Int: String] {
        Dictionary(uniqueKeysWithValues: def.operations.compactMap { op in op.operationID.map { (op.seq, $0) } })
    }
}
