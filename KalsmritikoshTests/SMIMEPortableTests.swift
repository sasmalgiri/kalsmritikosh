//
//  SMIMEPortableTests.swift
//  KalsmritikoshTests
//
//  E-mail and attachments (owner 2026-12-21: mailin's tested code, all of it) — the portable CMS reader ported from
//  mailin (SyncCore/CMS*.swift) and what the Mac's e-mail reading does with it (SMIMEReading).
//
//  Part 1 is mailin's CMSPortableTests (ArchiveCoreTests), its pure-Swift rows converted to Swift Testing, unchanged in
//  what they assert: throwaway identities made in the test (RSA from the Security framework, EC from CryptoKit),
//  self-signed certificates written by CMSBuilder, nothing stored in a keychain. mailin's three OpenSSL interop rows are
//  not ported: they run the `openssl` tool, which the sandboxed test host cannot start.
//
//  Part 2 is the e-mail path: a multipart/signed message whose signature holds, one altered after signing, a signer
//  that is not the sender, an opaque signed p7m, an encrypted message opened with the recipient's key (and read: its
//  text and its attachment), and one with no matching key (locked, the recipients named).
//

import Foundation
import CryptoKit
import Security
import Testing
@testable import Kalsmritikosh

@Suite("S/MIME: mailin's portable CMS reader, signatures checked and envelopes opened")
struct SMIMEPortableTests {

    // MARK: Throwaway identities (mailin CMSPortableTests)

    struct Identity {
        let privateKey: SecKey
        let certificate: X509Certificate
        var operation: CMSPrivateKeyOperation { CMSSecKeyOperation.operation(privateKey: privateKey, certificate: certificate) }
    }

    static func rsaIdentity(_ cn: String = "R6 RSA test", email: String = "r6-rsa@example.invalid",
                            ski: [UInt8]? = Array(repeating: 0x5A, count: 20)) throws -> Identity {
        var error: Unmanaged<CFError>?
        let attributes: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeySizeInBits: 2048]
        let key = try #require(SecKeyCreateRandomKey(attributes as CFDictionary, &error), "RSA key generation")
        let pub = try #require(SecKeyCopyPublicKey(key))
        let der = try CMSBuilder.selfSignedCertificate(commonName: cn, email: email,
                                                       subjectPublicKeyInfo: try CMSBuilder.subjectPublicKeyInfo(pub),
                                                       serial: CMSBuilder.random(9), subjectKeyIdentifier: ski, ec: false) { tbs in
            [UInt8]((SecKeyCreateSignature(key, .rsaSignatureMessagePKCS1v15SHA256, Data(tbs) as CFData, nil) as Data?) ?? Data())
        }
        return Identity(privateKey: key, certificate: try X509Certificate(der: der))
    }

    /// An EC P-256 identity whose private key is a Security-framework key made from a CryptoKit key.
    static func ecIdentity(_ cn: String = "R6 EC test") throws -> Identity {
        let ka = P256.KeyAgreement.PrivateKey()
        let signer = try P256.Signing.PrivateKey(rawRepresentation: ka.rawRepresentation)
        let attributes: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeyClass: kSecAttrKeyClassPrivate, kSecAttrKeySizeInBits: 256]
        let key = try #require(SecKeyCreateWithData(ka.x963Representation as CFData, attributes as CFDictionary, nil), "EC key import")
        let der = try CMSBuilder.selfSignedCertificate(commonName: cn, email: "r6-ec@example.invalid",
                                                       subjectPublicKeyInfo: try CMSBuilder.ecSubjectPublicKeyInfo(point: [UInt8](ka.publicKey.x963Representation)),
                                                       serial: [0x01, 0x23, 0x45], subjectKeyIdentifier: Array(repeating: 0xEC, count: 20), ec: true) { tbs in
            [UInt8](try signer.signature(for: Data(tbs)).derRepresentation)
        }
        return Identity(privateKey: key, certificate: try X509Certificate(der: der))
    }

    static func sign(_ id: Identity, _ alg: SecKeyAlgorithm) -> ([UInt8]) throws -> [UInt8] {
        { [UInt8]((SecKeyCreateSignature(id.privateKey, alg, Data($0) as CFData, nil) as Data?) ?? Data()) }
    }

    let message = Data("Content-Type: text/plain\r\n\r\nThe periwinkle ledger is sealed.\r\n".utf8)

    // MARK: Part 1 — mailin CMSPortableTests

    @Test("A self-signed certificate parses and is accepted by Security")
    func selfSignedCertificate() throws {
        let id = try Self.rsaIdentity()
        #expect(id.certificate.commonName == "R6 RSA test")
        #expect(id.certificate.issuerDER == id.certificate.subjectDER)
        #expect(id.certificate.subjectKeyIdentifier == Array(repeating: 0x5A, count: 20))
        #expect(id.certificate.emailAddresses == ["r6-rsa@example.invalid"])
        #expect(id.certificate.publicKey() != nil, "Security reads the certificate's key")
        #expect(id.certificate.issuerAndSerial.matches(id.certificate))
        #expect(CMSRecipientIdentifier.subjectKeyIdentifier(Array(repeating: 0x5A, count: 20)).matches(id.certificate))
        #expect(!CMSRecipientIdentifier.subjectKeyIdentifier([1, 2, 3]).matches(id.certificate))
    }

    @Test("RSA envelopes, every cipher and padding, decrypt through the key operation")
    func rsaEnvelopes() throws {
        let id = try Self.rsaIdentity()
        let pub = try #require(SecKeyCopyPublicKey(id.privateKey))
        let ski = try #require(id.certificate.subjectKeyIdentifier)
        let cases: [(CMSBuilder.Cipher, CMSHash?, CMSRecipientIdentifier, String)] = [
            (.aesCBC(bits: 256), nil, id.certificate.issuerAndSerial, "AES-256-CBC"),
            (.aesCBC(bits: 128), .sha256, id.certificate.issuerAndSerial, "AES-128-CBC"),
            (.aesCBC(bits: 192), .sha1, .subjectKeyIdentifier(ski), "AES-192-CBC"),
            (.des3CBC, .sha512, id.certificate.issuerAndSerial, "3DES-CBC"),
            (.aesGCM(bits: 256), nil, id.certificate.issuerAndSerial, "AES-256-GCM"),
            (.aesGCM(bits: 128), .sha384, .subjectKeyIdentifier(ski), "AES-128-GCM"),
        ]
        for (cipher, oaep, rid, name) in cases {
            let env = try CMSBuilder.envelope(message, to: [.rsa(rid, publicKey: pub, oaep: oaep)], cipher: cipher)
            let opened = try CMSEnvelope.decrypt(env, keyOperation: id.operation)
            #expect(opened.content == message, "\(name)")
            #expect(opened.contentAlgorithm == name)
            #expect(opened.recipient == rid)
            #expect(opened.authenticated == name.hasSuffix("GCM"))
            #expect(try CMSPortable.content(of: env, keyOperation: id.operation) == message)
        }
    }

    @Test("ECDH envelopes (P-256 SecKey; P-384 and P-521 CryptoKit) decrypt")
    func ecdhEnvelopes() throws {
        let id = try Self.ecIdentity()
        let pub = try #require(SecKeyCopyPublicKey(id.privateKey))
        let point = try #require(SecKeyCopyExternalRepresentation(pub, nil) as Data?)
        for kdf in CMSHash.allCases {
            for cipher in [CMSBuilder.Cipher.aesCBC(bits: 128), .aesCBC(bits: 256), .aesGCM(bits: 256)] {
                let env = try CMSBuilder.envelope(message, to: [.ecdh(id.certificate.issuerAndSerial, publicKey: point, kdf: kdf)], cipher: cipher)
                #expect(try CMSEnvelope.decrypt(env, keyOperation: id.operation).content == message, "\(kdf) \(cipher)")
            }
        }
        let p384 = P384.KeyAgreement.PrivateKey(), p521 = P521.KeyAgreement.PrivateKey()
        let ski: CMSRecipientIdentifier = .subjectKeyIdentifier([9, 9, 9])
        let rows: [(Data, (Data) throws -> SharedSecret)] = [
            (p384.publicKey.x963Representation, { try p384.sharedSecretFromKeyAgreement(with: .init(x963Representation: $0)) }),
            (p521.publicKey.x963Representation, { try p521.sharedSecretFromKeyAgreement(with: .init(x963Representation: $0)) }),
        ]
        for (pubPoint, agree) in rows {
            let env = try CMSBuilder.envelope(message, to: [.ecdh(ski, publicKey: pubPoint, kdf: .sha384)], cipher: .aesGCM(bits: 256))
            let opened = try CMSEnvelope.decrypt(env) { rid, request in
                guard rid == ski, case .ecdh(_, let e) = request else { return nil }
                return try agree(e).withUnsafeBytes { Data($0) }
            }
            #expect(opened.content == message)
        }
    }

    @Test("Wrong key, no key and a tampered tag are locked with a reason")
    func lockedWithAReason() throws {
        let id = try Self.rsaIdentity(), other = try Self.rsaIdentity("someone else")
        let pub = try #require(SecKeyCopyPublicKey(id.privateKey))
        let env = try CMSBuilder.envelope(message, to: [.rsa(id.certificate.issuerAndSerial, publicKey: pub, oaep: nil)])
        do {
            _ = try CMSEnvelope.decrypt(env, keyOperation: other.operation)
            Issue.record("no identity names the recipient")
        } catch CMSError.noMatchingKey(let recipients) {
            #expect(recipients == [id.certificate.issuerAndSerial])
        }
        let liar = CMSSecKeyOperation.operation(privateKey: other.privateKey, certificate: id.certificate)
        do {
            _ = try CMSEnvelope.decrypt(env, keyOperation: liar)
            Issue.record("the wrong key must not open it")
        } catch CMSError.decryptionFailed {}
        let ec = try Self.ecIdentity(), ecOther = try Self.ecIdentity("other")
        let ecPub = try #require(SecKeyCopyPublicKey(ec.privateKey))
        let point = try #require(SecKeyCopyExternalRepresentation(ecPub, nil) as Data?)
        let ecEnv = try CMSBuilder.envelope(message, to: [.ecdh(ec.certificate.issuerAndSerial, publicKey: point, kdf: .sha256)])
        do {
            _ = try CMSEnvelope.decrypt(ecEnv, keyOperation: CMSSecKeyOperation.operation(privateKey: ecOther.privateKey, certificate: ec.certificate))
            Issue.record("the wrong EC key must not open it")
        } catch CMSError.decryptionFailed(let why) {
            #expect(why.contains("key wrap"), "\(why)")
        }
        var gcm = [UInt8](try CMSBuilder.envelope(message, to: [.rsa(id.certificate.issuerAndSerial, publicKey: pub, oaep: nil)], cipher: .aesGCM(bits: 256)))
        let ct = try CMSEnvelope.Parsed(Data(gcm)).encryptedContent
        let at = try #require(gcm.indices.first { Array(gcm[$0..<min($0 + ct.count, gcm.count)]) == ct })
        gcm[at] ^= 0x01
        #expect(throws: CMSError.authenticationFailed) { try CMSEnvelope.decrypt(Data(gcm), keyOperation: id.operation) }
        do {
            _ = try CMSEnvelope.decrypt(Data([0x30, 0x82, 0x01, 0x00, 0x06, 0x09]), keyOperation: id.operation)
            Issue.record("not CMS")
        } catch CMSError.malformed {}
        let signed = try CMSBuilder.signed(message, detached: false, certificate: id.certificate, signatureAlgorithmOID: CMSOID.sha256WithRSA,
                                           sign: Self.sign(id, .rsaSignatureMessagePKCS1v15SHA256))
        #expect(throws: CMSError.unexpectedContentType(CMSOID.signedData)) { try CMSEnvelope.decrypt(signed, keyOperation: id.operation) }
        #expect(try CMSPortable.content(of: signed, keyOperation: id.operation) == message, "signed data yields its content")
    }

    @Test("Hostile lengths and nesting are malformed, not a crash")
    func hostileInput() {
        let cases: [[UInt8]] = [
            [], [0x30], [0x30, 0x84, 0xFF, 0xFF, 0xFF, 0xFF], [0x30, 0x80, 0x30, 0x80],
            Array(repeating: 0x30, count: 200) + Array(repeating: 0x80, count: 1),
            Array(repeating: [0x30, 0x80], count: 100).flatMap { $0 },
        ]
        for bytes in cases {
            #expect(throws: (any Error).self) { try CMSEnvelope.decrypt(Data(bytes)) { _, _ in nil } }
            #expect(throws: (any Error).self) { try CMSSignedData.verify(Data(bytes)) }
        }
    }

    @Test("SignedData, opaque and detached, RSA and ECDSA, verifies; tampering is caught")
    func signedData() throws {
        let rsa = try Self.rsaIdentity(), ec = try Self.ecIdentity()
        let signers: [(Identity, String, SecKeyAlgorithm, CMSHash)] = [
            (rsa, CMSOID.sha256WithRSA, .rsaSignatureMessagePKCS1v15SHA256, .sha256),
            (rsa, CMSOID.rsaEncryption, .rsaSignatureMessagePKCS1v15SHA512, .sha512),
            (ec, CMSOID.ecdsaSHA256, .ecdsaSignatureMessageX962SHA256, .sha256),
            (ec, CMSOID.ecdsaSHA384, .ecdsaSignatureMessageX962SHA384, .sha384),
        ]
        for (id, sigOID, alg, hash) in signers {
            for detached in [false, true] {
                for bySKI in [false, true] {
                    let sig = try CMSBuilder.signed(message, detached: detached, certificate: id.certificate, bySubjectKeyIdentifier: bySKI,
                                                    hash: hash, signatureAlgorithmOID: sigOID, sign: Self.sign(id, alg))
                    let label = "\(sigOID) detached=\(detached) ski=\(bySKI)"
                    let good = try CMSSignedData.verify(sig, detachedContent: detached ? message : nil)
                    #expect(good.map(\.outcome) == [.valid], "\(label)")
                    #expect(good.first?.signer == id.certificate, "\(label)")
                    #expect(good.first?.signingTime != nil, "\(label)")
                    var altered = message; altered[altered.count - 3] ^= 0x20
                    if detached {
                        #expect(try CMSSignedData.verify(sig, detachedContent: altered).map(\.outcome) == [.contentAltered], "\(label)")
                        #expect(try CMSSignedData.verify(sig).map(\.outcome) == [.contentMissing], "\(label)")
                    } else {
                        var bytes = [UInt8](sig)
                        let at = try #require(bytes.indices.first { Array(bytes[$0..<min($0 + message.count, bytes.count)]) == [UInt8](message) })
                        bytes[at + message.count - 3] ^= 0x20
                        #expect(try CMSSignedData.verify(Data(bytes)).map(\.outcome) == [.contentAltered], "\(label)")
                    }
                }
            }
        }
        let other = try Self.rsaIdentity("impostor")
        let forged = try CMSBuilder.signed(message, detached: false, certificate: rsa.certificate, signatureAlgorithmOID: CMSOID.sha256WithRSA,
                                           sign: Self.sign(other, .rsaSignatureMessagePKCS1v15SHA256))
        #expect(try CMSSignedData.verify(forged).map(\.outcome) == [.badSignature])
        #expect(throws: (any Error).self) { try CMSSignedData.verify(try CMSBuilder.envelope(message, to: [])) }
    }

    // MARK: Part 2 — the e-mail path

    /// The signed entity (CRLF), as Apple Mail writes it inside multipart/signed.
    static let entity = "Content-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: 7bit\r\n\r\nPayment of 4,750.00 approved, ref SIG-2207.\r\n"

    /// A multipart/signed message signed by `id`; `tamper` changes the text after signing.
    static func multipartSigned(_ id: Identity, from: String, tamper: Bool = false) throws -> Data {
        // RFC 1847: the CRLF before the next delimiter belongs to the delimiter — the signed content ends without it
        // ("\r\n" is one Character, so dropLast(1) removes exactly the CRLF).
        let sig = try CMSBuilder.signed(Data(entity.dropLast(1).utf8), detached: true, certificate: id.certificate,
                                        signatureAlgorithmOID: CMSOID.sha256WithRSA, sign: sign(id, .rsaSignatureMessagePKCS1v15SHA256))
        let shown = tamper ? entity.replacingOccurrences(of: "4,750.00", with: "7,450.00") : entity
        let b64 = sig.base64EncodedString(options: [.lineLength76Characters, .endLineWithCarriageReturn, .endLineWithLineFeed])
        let raw = "From: \(from)\r\nTo: Ann Rao <ann@example.invalid>\r\nSubject: Approval\r\nMessage-ID: <sig1@example.invalid>\r\n"
            + "MIME-Version: 1.0\r\nContent-Type: multipart/signed; protocol=\"application/pkcs7-signature\"; micalg=sha-256; boundary=\"SIGB\"\r\n\r\n"
            + "--SIGB\r\n" + shown + "--SIGB\r\nContent-Type: application/pkcs7-signature; name=smime.p7s\r\n"
            + "Content-Transfer-Encoding: base64\r\nContent-Disposition: attachment; filename=smime.p7s\r\n\r\n" + b64 + "\r\n--SIGB--\r\n"
        return Data(raw.utf8)
    }

    static func decode(_ eml: Data, keyOperation: CMSPrivateKeyOperation? = nil) -> EmailLoader.DecodedBody {
        let (headers, body) = EmailStructuralParser.splitHeadersAndBody(String(decoding: eml, as: UTF8.self))
        return EmailLoader.decodeBody(headers: headers, body: body, for: URL(fileURLWithPath: "/tmp/s.eml"), stageAttachments: true,
                                      keyOperation: keyOperation)
    }

    static func cleanUp(_ d: EmailLoader.DecodedBody) {
        if let dir = d.attachments.first?.deletingLastPathComponent() { try? FileManager.default.removeItem(at: dir) }
    }

    @Test("multipart/signed by the sender: valid; the text is read; the parser states the verdict and the signer")
    func multipartSignedValid() async throws {
        let id = try Self.rsaIdentity("Bernard Chung", email: "bernard@example.invalid")
        let eml = try Self.multipartSigned(id, from: "Bernard Chung <Bernard@Example.invalid>")
        let d = Self.decode(eml)
        defer { Self.cleanUp(d) }
        #expect(d.signed && d.text.contains("SIG-2207"))
        let sig = try #require(d.signatures.first)
        // Self-signed: the chain is not trusted, so the signature is valid with an untrusted certificate — never "trusted".
        #expect(sig.verdict == .validUntrustedCert, "\(sig)")
        #expect(sig.signerName == "Bernard Chung" && sig.signerEmail == "bernard@example.invalid")
        let doc = try await EmailStructuralParser().parse(data: eml, filename: "s.eml", type: .eml, logicalSourceID: UUID(), sourceVersionID: UUID())
        #expect(doc.warnings.contains { $0.code == "eml.signed" && $0.message.contains("Valid Signature — Untrusted Certificate") && $0.message.contains("Bernard Chung") })
        #expect(!doc.blocks.contains { $0.kind == .attachment && $0.rawText.hasSuffix(".p7s") }, "the signature is not a document")
    }

    @Test("multipart/signed changed after signing: invalid, said as a warning; the signer is not the sender: mismatch")
    func multipartSignedTamperedAndMismatch() async throws {
        let id = try Self.rsaIdentity("Bernard Chung", email: "bernard@example.invalid")
        let tampered = try Self.multipartSigned(id, from: "bernard@example.invalid", tamper: true)
        let d = Self.decode(tampered)
        defer { Self.cleanUp(d) }
        #expect(d.signatures.first?.verdict == .invalid && d.signatures.first?.detail?.contains("changed after signing") == true)
        let doc = try await EmailStructuralParser().parse(data: tampered, filename: "t.eml", type: .eml, logicalSourceID: UUID(), sourceVersionID: UUID())
        #expect(doc.warnings.contains { $0.code == EmailStructuralParser.signatureInvalidCode && $0.severity == .warning })
        let other = Self.decode(try Self.multipartSigned(id, from: "Mallory <mallory@example.invalid>"))
        defer { Self.cleanUp(other) }
        #expect(other.signatures.first?.verdict == .validSignerMismatch)
        // The canonical form: a message stored with LF line endings verifies the same.
        let lf = String(decoding: try Self.multipartSigned(id, from: "bernard@example.invalid"), as: UTF8.self).replacingOccurrences(of: "\r\n", with: "\n")
        let lfDecoded = Self.decode(Data(lf.utf8))
        defer { Self.cleanUp(lfDecoded) }
        #expect(lfDecoded.signatures.first?.verdict == .validUntrustedCert, "\(lfDecoded.signatures)")
    }

    @Test("Opaque signed smime.p7m: the content is read and its signature checked")
    func opaqueSigned() throws {
        let id = try Self.rsaIdentity("Ann Rao", email: "ann@example.invalid")
        let p7m = try CMSBuilder.signed(Data(Self.entity.utf8), detached: false, certificate: id.certificate,
                                        signatureAlgorithmOID: CMSOID.sha256WithRSA, sign: Self.sign(id, .rsaSignatureMessagePKCS1v15SHA256))
        let raw = "From: ann@example.invalid\r\nSubject: P\r\nMIME-Version: 1.0\r\nContent-Type: application/pkcs7-mime; smime-type=signed-data; name=smime.p7m\r\n"
            + "Content-Transfer-Encoding: base64\r\n\r\n" + p7m.base64EncodedString(options: [.lineLength76Characters, .endLineWithCarriageReturn, .endLineWithLineFeed]) + "\r\n"
        let d = Self.decode(Data(raw.utf8))
        defer { Self.cleanUp(d) }
        #expect(d.text.contains("SIG-2207"))
        #expect(d.signatures.map(\.verdict) == [.validUntrustedCert])
    }

    /// An encrypted message for `id` whose content is a multipart message with a text and a file.
    static func encryptedMessage(for id: Identity) throws -> Data {
        let inner = "Content-Type: multipart/mixed; boundary=\"IN\"\r\n\r\n--IN\r\nContent-Type: text/plain\r\n\r\nSettlement figure ENC-5521 agreed.\r\n"
            + "--IN\r\nContent-Type: text/plain; name=terms.txt\r\nContent-Disposition: attachment; filename=terms.txt\r\n\r\nTerms TRM-8812\r\n--IN--\r\n"
        let pub = try #require(SecKeyCopyPublicKey(id.privateKey))
        let env = try CMSBuilder.envelope(Data(inner.utf8), to: [.rsa(id.certificate.issuerAndSerial, publicKey: pub, oaep: .sha256)], cipher: .aesGCM(bits: 256))
        let raw = "From: Cara Lim <cara@example.invalid>\r\nSubject: Settlement\r\nMIME-Version: 1.0\r\n"
            + "Content-Type: application/pkcs7-mime; smime-type=enveloped-data; name=smime.p7m\r\nContent-Transfer-Encoding: base64\r\n\r\n"
            + env.base64EncodedString(options: [.lineLength76Characters, .endLineWithCarriageReturn, .endLineWithLineFeed]) + "\r\n"
        return Data(raw.utf8)
    }

    @Test("An encrypted message is opened with the recipient's key and read — its text and its attachment")
    func encryptedOpened() async throws {
        let id = try Self.rsaIdentity("Recipient", email: "ann@example.invalid")
        let eml = try Self.encryptedMessage(for: id)
        let d = Self.decode(eml, keyOperation: id.operation)
        defer { Self.cleanUp(d) }
        #expect(d.decrypted && !d.encrypted && d.notRead.isEmpty, "\(d.lockedReasons)")
        #expect(d.text.contains("ENC-5521"), "\(d.text)")
        let file = try #require(d.attachments.first { $0.lastPathComponent.hasPrefix("terms") })
        #expect(try String(decoding: Data(contentsOf: file), as: UTF8.self).contains("TRM-8812"))
        // Through the parser, with the key from the (test) keychain seam.
        SMIMEReading.testKeys = [(id.privateKey, id.certificate)]
        defer { SMIMEReading.testKeys = nil }
        let doc = try await EmailStructuralParser().parse(data: eml, filename: "e.eml", type: .eml, logicalSourceID: UUID(), sourceVersionID: UUID())
        #expect(doc.extractionStatus == .complete)
        #expect(doc.warnings.contains { $0.code == EmailStructuralParser.decryptedCode })
        #expect(doc.blocks.contains { $0.kind == .emailBody && $0.rawText.contains("ENC-5521") })
    }

    @Test("Without the recipient's key the message stays encrypted, the recipients named — never an empty message")
    func encryptedLocked() throws {
        let id = try Self.rsaIdentity("Recipient", email: "ann@example.invalid"), other = try Self.rsaIdentity("Someone else")
        let d = Self.decode(try Self.encryptedMessage(for: id), keyOperation: other.operation)
        #expect(d.encrypted && !d.decrypted)
        #expect(d.notRead == [EmailLoader.NotReadAttachment(name: "smime.p7m", reason: EmailLoader.notReadEncrypted)])
        #expect(d.lockedReasons.first?.contains("no matching private key") == true, "\(d.lockedReasons)")
        #expect(d.lockedReasons.first?.contains("Recipient") == true, "the recipient named: \(d.lockedReasons)")
    }

    // MARK: Part 3 — importing a key file (Settings ▸ Document reading ▸ Encrypted e-mail)

    /// A throwaway identity (CN "Test Recipient", recipient@example.invalid) made with openssl for these tests; its
    /// password is "right-password". Only refusals are exercised: a successful import writes to this Mac's keychain.
    static let p12 = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/Mail/test-identity.p12")

    @Test("Importing a key file: not a key file, and the wrong password, are refused with their reason — nothing is added")
    func importRefusals() throws {
        #expect(throws: SMIMEReading.ImportError.notPKCS12) { try SMIMEReading.importPKCS12(Data("not a key file".utf8), password: "x") }
        let data = try Data(contentsOf: Self.p12)
        #expect(throws: SMIMEReading.ImportError.wrongPassword) { try SMIMEReading.importPKCS12(data, password: "wrong-password") }
        #expect(SMIMEReading.describe(SMIMEReading.ImportError.wrongPassword) == "The password did not open the file.")
        #expect(SMIMEReading.describe(SMIMEReading.ImportError.notPKCS12) == "The file is not a .p12 / .pfx key file.")
        #expect(SMIMEReading.describe(SMIMEReading.ImportError.keychain(-25300)) == "The keychain refused the key (-25300).")
    }
}
