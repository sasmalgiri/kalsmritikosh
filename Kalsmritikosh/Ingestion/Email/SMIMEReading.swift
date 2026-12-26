//
//  SMIMEReading.swift
//  Kalsmritikosh
//
//  E-mail and attachments (owner 2026-12-21: "we already have mailin codes … that are already tested code, all of
//  them") — S/MIME signatures CHECKED and S/MIME encrypted mail OPENED with the recipient's own key, through mailin's
//  portable CMS reader (SyncCore/CMSASN1, CMSSignedData, CMSEnvelope, CMSSecKeyOperation; tested in mailin by
//  CMSPortableTests). Ported from mailin's app layer (maxmailin/SMIMEHandler.swift: the verdict mapping, the sender
//  check and the S/MIME trust policy; SMIMEPortable.swift; SMIMEKeychainIdentities.swift), with the verdict rules
//  unchanged:
//    • valid + trusted chain (Apple's S/MIME policy, no network fetching) → "valid, trusted signer"; an expired signer
//      certificate is never trusted; a valid signature whose certificate does not carry the From address is
//      "signer does not match sender", whatever the chain says;
//    • digest mismatch or bad signature bytes → "invalid" (the content was changed after signing, or the signature is
//      wrong) — the strongest negative claim;
//    • anything that allows no conclusion (malformed, no signer certificate, detached content missing, an algorithm not
//      read) → "unverifiable", never shown as valid or invalid.
//  Decryption: the private key never leaves the keychain — each recipient the envelope names is answered by the
//  keychain identity whose certificate it names (SecKeyCreateDecryptedData / SecKeyCopyKeyExchangeResult). The
//  keychain is searched only when an encrypted message is met. No identity → the message stays "encrypted e-mail",
//  with the recipients it was encrypted for.
//

import Foundation
import Security
import os

nonisolated enum SMIMEReading {

    // MARK: Signatures

    /// mailin SMIMEHandler.SignatureStatus (without "not signed": an unsigned message carries no verdict). The raw
    /// value is the stable English record.
    enum Verdict: String, Sendable, Codable, CaseIterable {
        case validTrusted = "Valid — Trusted Signer"
        case validUntrustedCert = "Valid Signature — Untrusted Certificate"
        case validSignerMismatch = "Valid Signature — Signer Does Not Match Sender"
        case invalid = "Invalid — Failed Cryptographic Check"
        case unverifiable = "Unverifiable"

        var isValid: Bool { self == .validTrusted || self == .validUntrustedCert || self == .validSignerMismatch }
    }

    struct Signature: Sendable, Equatable {
        let verdict: Verdict
        let signerName: String?
        let signerEmail: String?
        /// Why no conclusion was possible, or what failed (for the record; English).
        let detail: String?
    }

    /// mailin SMIMEHandler.senderAddress: the address part of a From header, lower-cased.
    static func senderAddress(_ from: String?) -> String? {
        guard let from else { return nil }
        var part = Substring(from)
        if let open = from.lastIndex(of: "<"), let close = from[open...].firstIndex(of: ">") {
            part = from[from.index(after: open)..<close]
        }
        let address = part.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return address.contains("@") ? address : nil
    }

    /// mailin SMIMEHandler.senderChecked: a valid signature vouches for the sender only when the signer certificate
    /// carries the From address.
    static func senderChecked(_ verdict: Verdict, signerEmails: [String], from: String?) -> Verdict {
        guard verdict == .validTrusted || verdict == .validUntrustedCert, let sender = senderAddress(from) else { return verdict }
        let signers = Set(signerEmails.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        return signers.contains(sender) ? verdict : .validSignerMismatch
    }

    /// Checks one SignedData blob (opaque smime.p7m, or the smime.p7s of multipart/signed with `detachedContent`, the
    /// signed entity in canonical CRLF form). Trust is judged offline (no certificate fetching).
    static func verify(signedData: Data, detachedContent: Data?, from: String?) -> Signature {
        let results: [CMSSignatureVerification]
        do {
            results = try CMSSignedData.verify(signedData, detachedContent: detachedContent)
        } catch {
            KalsmritikoshLog.ingestion.notice("S/MIME: the signature could not be read: \(String(describing: error), privacy: .public)")
            return Signature(verdict: .unverifiable, signerName: nil, signerEmail: nil, detail: "the signature could not be read (\(error))")
        }
        guard let first = results.first else {
            return Signature(verdict: .unverifiable, signerName: nil, signerEmail: nil, detail: "the signature names no signer")
        }
        let name = first.signer?.commonName, email = first.signer?.emailAddresses.first
        switch first.outcome {
        case .contentAltered:
            return Signature(verdict: .invalid, signerName: name, signerEmail: email, detail: "the content was changed after signing")
        case .badSignature:
            return Signature(verdict: .invalid, signerName: name, signerEmail: email, detail: "the signature does not verify with the signer's key")
        case .contentMissing:
            return Signature(verdict: .unverifiable, signerName: name, signerEmail: email, detail: "the signed content could not be reconstructed")
        case .signerCertificateMissing:
            return Signature(verdict: .unverifiable, signerName: nil, signerEmail: nil, detail: "the signer's certificate is not in the message")
        case .unsupported(let what):
            return Signature(verdict: .unverifiable, signerName: name, signerEmail: email, detail: "\(what) is not checked")
        case .valid:
            guard let signer = first.signer, let leaf = SecCertificateCreateWithData(nil, Data(signer.der) as CFData) else {
                return Signature(verdict: .unverifiable, signerName: nil, signerEmail: nil, detail: "the signer's certificate is not in the message")
            }
            let others = first.certificates.filter { $0 != signer }.compactMap { SecCertificateCreateWithData(nil, Data($0.der) as CFData) }
            var trusted = false
            var trust: SecTrust?
            if let policy = SecPolicyCreateWithProperties(kSecPolicyAppleSMIME, nil),
               SecTrustCreateWithCertificates([leaf] + others as CFArray, policy, &trust) == errSecSuccess, let trust {
                SecTrustSetNetworkFetchAllowed(trust, false)
                trusted = SecTrustEvaluateWithError(trust, nil)
            }
            let expired = signer.notAfter.map { Date() > $0 } ?? false
            let verdict: Verdict = trusted && !expired ? .validTrusted : .validUntrustedCert
            return Signature(verdict: senderChecked(verdict, signerEmails: signer.emailAddresses, from: from),
                             signerName: name, signerEmail: email, detail: expired ? "the signer's certificate has expired" : nil)
        }
    }

    /// mailin SMIMEHandler.detachedSignedEntity, on a multipart/signed BODY: the first part exactly as signed — the
    /// lines between the first delimiter and the next one, in canonical CRLF form (stores often rewrite CRLF to LF; the
    /// signer's digest was over CRLF). nil when the structure is not the two parts multipart/signed has: then no
    /// verdict is claimed from the wrong bytes.
    static func detachedSignedEntity(body: String, boundary: String) -> Data? {
        let lines = body.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let delimiter = "--" + boundary
        guard let open = lines.firstIndex(where: { $0 == delimiter }) else { return nil }
        let start = open + 1
        guard start < lines.endIndex, let close = lines[start...].firstIndex(where: { $0.hasPrefix(delimiter) }),
              lines[close] == delimiter else { return nil }
        let entity = lines[start..<close]
        guard !entity.isEmpty else { return nil }
        return Data(entity.joined(separator: "\r\n").utf8)
    }

    // MARK: Decryption

    /// For tests: in-memory keys used instead of the keychain (nil = the keychain).
    nonisolated(unsafe) static var testKeys: [(privateKey: SecKey, certificate: X509Certificate)]?

    /// mailin SMIMEKeychainIdentities.all: every certificate-and-private-key pair this app may use (login and
    /// data-protection keychains on the Mac).
    static func keychainKeys() -> [(privateKey: SecKey, certificate: X509Certificate)] {
        var queries: [[CFString: Any]] = [[kSecClass: kSecClassIdentity, kSecReturnRef: true, kSecMatchLimit: kSecMatchLimitAll]]
        #if os(macOS)
        queries.append([kSecClass: kSecClassIdentity, kSecReturnRef: true, kSecMatchLimit: kSecMatchLimitAll, kSecUseDataProtectionKeychain: true])
        #endif
        var out: [(privateKey: SecKey, certificate: X509Certificate)] = []
        var seen = Set<[UInt8]>()
        for query in queries {
            var result: CFTypeRef?
            guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let refs = result as? [SecIdentity] else { continue }
            for ref in refs {
                var cert: SecCertificate?
                var key: SecKey?
                guard SecIdentityCopyCertificate(ref, &cert) == errSecSuccess, let cert,
                      SecIdentityCopyPrivateKey(ref, &key) == errSecSuccess, let key,
                      let parsed = try? X509Certificate(der: [UInt8](SecCertificateCopyData(cert) as Data)),
                      seen.insert(parsed.der).inserted else { continue }
                out.append((key, parsed))
            }
        }
        return out
    }

    /// The keychain identities that look like S/MIME ones (the certificate names an e-mail address) — what Settings lists
    /// (mailin SMIMEKeychainIdentities.mailIdentities).
    static func mailIdentities() -> [X509Certificate] {
        keychainKeys().map(\.certificate).filter { !$0.emailAddresses.isEmpty }
    }

    enum ImportError: Error, Equatable {
        case wrongPassword
        case notPKCS12
        case noIdentity
        case keychain(OSStatus)
    }

    /// mailin SMIMEKeychainIdentities.importPKCS12: opens a .p12 / .pfx with its password and adds its identity to this
    /// Mac's keychain, where the key stays. The password is used for this call only and never kept. Returns the
    /// certificate imported.
    @discardableResult
    static func importPKCS12(_ data: Data, password: String) throws -> X509Certificate {
        var items: CFArray?
        let options: [CFString: Any] = [kSecImportExportPassphrase: password]
        let status = SecPKCS12Import(data as CFData, options as CFDictionary, &items)
        switch status {
        case errSecSuccess: break
        case errSecAuthFailed, errSecPkcs12VerifyFailure: throw ImportError.wrongPassword
        case errSecDecode, errSecUnknownFormat: throw ImportError.notPKCS12
        default:
            KalsmritikoshLog.ingestion.error("S/MIME: a key file could not be opened: \(status, privacy: .public)")
            throw ImportError.keychain(status)
        }
        guard let entries = items as? [[CFString: Any]],
              let first = entries.first(where: { $0[kSecImportItemIdentity] != nil }),
              let anyIdentity = first[kSecImportItemIdentity] else { throw ImportError.noIdentity }
        // A CF type: check its type ID, then the cast cannot fail (no force-cast).
        let cfIdentity = anyIdentity as CFTypeRef
        guard CFGetTypeID(cfIdentity) == SecIdentityGetTypeID() else { throw ImportError.noIdentity }
        let ref = unsafeDowncast(cfIdentity, to: SecIdentity.self)
        var cert: SecCertificate?
        guard SecIdentityCopyCertificate(ref, &cert) == errSecSuccess, let cert,
              let parsed = try? X509Certificate(der: [UInt8](SecCertificateCopyData(cert) as Data)) else { throw ImportError.noIdentity }
        var add: [CFString: Any] = [kSecValueRef: ref, kSecAttrLabel: "Kalsmritikosh S/MIME — \(parsed.commonName ?? parsed.emailAddresses.first ?? "")"]
        #if os(iOS)
        add[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        #endif
        let added = SecItemAdd(add as CFDictionary, nil)
        guard added == errSecSuccess || added == errSecDuplicateItem else {
            KalsmritikoshLog.ingestion.error("S/MIME: the keychain refused an imported identity: \(added, privacy: .public)")
            throw ImportError.keychain(added)
        }
        KalsmritikoshLog.ingestion.notice("S/MIME: an identity was imported into the keychain")
        return parsed
    }

    /// What an import failure says (mailin SMIMEKeychainIdentities.describe).
    static func describe(_ error: Error) -> String {
        switch error as? ImportError {
        case .wrongPassword: return String(localized: "The password did not open the file.", bundle: L10n.bundle)
        case .notPKCS12: return String(localized: "The file is not a .p12 / .pfx key file.", bundle: L10n.bundle)
        case .noIdentity: return String(localized: "The file holds no certificate with its private key.", bundle: L10n.bundle)
        // The status code as written (a number format would group it: "-25,300").
        case .keychain(let status): return String(localized: "The keychain refused the key (\(String(status))).", bundle: L10n.bundle)
        case nil: return error.localizedDescription
        }
    }

    /// mailin SMIMEKeychainIdentities.keyOperation: the keychain is searched once, on the first recipient asked about.
    static func keyOperation() -> CMSPrivateKeyOperation {
        var cached: CMSPrivateKeyOperation?
        return { recipient, request in
            if cached == nil { cached = CMSSecKeyOperation.operation(keys: testKeys ?? keychainKeys()) }
            return try cached?(recipient, request)
        }
    }

    enum Opened: Sendable {
        /// The envelope's content (a MIME entity) and the algorithm that protected it.
        case content(Data, algorithm: String)
        /// Not opened, with the reason (English, for the record and the warning).
        case locked(String)
    }

    /// Opens an EnvelopedData / AuthEnvelopedData part with the recipient's key, or says why it stays locked
    /// (mailin SMIMEPortable.decodePortable + lockedReason).
    static func open(_ data: Data, keyOperation: CMSPrivateKeyOperation? = nil) -> Opened {
        do {
            let decrypted = try CMSEnvelope.decrypt(data, keyOperation: keyOperation ?? Self.keyOperation())
            guard !decrypted.content.isEmpty else { return .locked("the envelope holds no content") }
            return .content(decrypted.content, algorithm: decrypted.contentAlgorithm)
        } catch let error as CMSError {
            KalsmritikoshLog.ingestion.notice("S/MIME: an encrypted part was not opened: \(String(describing: error), privacy: .private)")
            return .locked(lockedReason(error))
        } catch {
            KalsmritikoshLog.ingestion.error("S/MIME: an encrypted part failed to open: \(String(describing: error), privacy: .private)")
            return .locked("the private key did not open the envelope (\(error.localizedDescription))")
        }
    }

    static func lockedReason(_ error: CMSError) -> String {
        switch error {
        case .noMatchingKey(let recipients):
            return "encrypted for \(recipients.map(\.description).joined(separator: "; ")); no matching private key in this Mac's keychain"
        case .decryptionFailed(let why):
            return "the private key in the keychain did not open the envelope (\(why))"
        case .authenticationFailed:
            return "the envelope's integrity check failed — the part was altered, or the key is not the recipient's"
        case .unsupported(let what):
            return "\(what) is not supported"
        case .malformed(let why):
            return "not a readable S/MIME envelope (\(why))"
        case .unexpectedContentType(let oid):
            return "not a readable S/MIME envelope (\(oid))"
        }
    }
}
