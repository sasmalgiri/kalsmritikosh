//
//  VideoContainersTests.swift
//  KalsmritikoshTests
//
//  Owner 2026-12-12 — .avi, .mkv and .webm videos are read like the other videos where macOS can open them, and otherwise
//  kept with what can be read of the file and a plain line that their sound was not read on this Mac. The fixtures are
//  built here byte by byte (one second of a 440 Hz tone): no third-party tool, no network.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Video containers — AVI, Matroska, WebM (owner 2026-12-12)")
struct VideoContainersTests {
    nonisolated struct FixedSpeech: AudioTranscribing {
        nonisolated var engineID: String { "test-fixed" }
        func transcribe(audioAt url: URL) async throws -> String { "The tone was heard." }
        func transcribeSegments(audioAt url: URL) async throws -> [ASRSegment] { [] }
        nonisolated var segmentsAreAuthoritative: Bool { false }
    }

    static let rate = 16_000

    static func pcm() -> Data {
        var d = Data()
        for i in 0..<rate {
            let phase = 2 * Double.pi * 440 * Double(i) / Double(rate)
            let v = Int16(8_000 * sin(phase))
            withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) }
        }
        return d
    }

    // MARK: EBML (Matroska / WebM)

    static func size(_ n: Int) -> Data {
        // 8-byte size: 0x01 marker then 7 bytes.
        var d = Data([0x01])
        for shift in stride(from: 48, through: 0, by: -8) { d.append(UInt8((n >> shift) & 0xFF)) }
        return d
    }

    static func el(_ id: [UInt8], _ body: Data) -> Data { Data(id) + size(body.count) + body }
    static func uint(_ id: [UInt8], _ v: Int) -> Data {
        let bytes: [UInt8] = [24, 16, 8, 0].map { UInt8((v >> $0) & 0xFF) }
        return el(id, Data(bytes))
    }
    static func text(_ id: [UInt8], _ s: String) -> Data { el(id, Data(s.utf8)) }
    static func float(_ id: [UInt8], _ v: Double) -> Data {
        var d = Data()
        withUnsafeBytes(of: v.bitPattern.bigEndian) { d.append(contentsOf: $0) }
        return el(id, d)
    }

    static func matroska(docType: String, durationMs: Double = 1_000) -> Data {
        let header = el([0x1A, 0x45, 0xDF, 0xA3], cat([uint([0x42, 0x86], 1), text([0x42, 0x82], docType), uint([0x42, 0x87], 4)]))
        let info = el([0x15, 0x49, 0xA9, 0x66], cat([uint([0x2A, 0xD7, 0xB1], 1_000_000), float([0x44, 0x89], durationMs)]))
        let video = el([0xAE], cat([uint([0xD7], 1), uint([0x83], 1), text([0x86], "V_VP9")]))
        let audio = el([0xAE], cat([uint([0xD7], 2), uint([0x83], 2), text([0x86], "A_OPUS")]))
        let tracks = el([0x16, 0x54, 0xAE, 0x6B], cat([video, audio]))
        let block = cat([Data([0x82, 0x00, 0x00, 0x80]), pcm()])
        let cluster = el([0x1F, 0x43, 0xB6, 0x75], cat([uint([0xE7], 0), el([0xA3], block)]))
        return cat([header, el([0x18, 0x53, 0x80, 0x67], cat([info, tracks, cluster]))])
    }

    // MARK: AVI (RIFF, uncompressed 16-bit PCM)

    static func le32(_ v: Int) -> Data { withUnsafeBytes(of: UInt32(v).littleEndian) { Data($0) } }
    static func le16(_ v: Int) -> Data { withUnsafeBytes(of: UInt16(v).littleEndian) { Data($0) } }
    static func chunk(_ id: String, _ body: Data) -> Data {
        let pad = body.count % 2 == 1 ? Data([0]) : Data()
        return Data(id.utf8) + le32(body.count) + body + pad
    }
    static func list(_ type: String, _ body: Data) -> Data { chunk("LIST", Data(type.utf8) + body) }

    static func cat(_ parts: [Data]) -> Data { parts.reduce(into: Data()) { $0.append($1) } }

    static func avi() -> Data {
        let sound = pcm()
        let avih = cat([le32(1_000_000), le32(rate * 2), le32(0), le32(0x10), le32(1), le32(0), le32(1),
                        le32(sound.count), le32(0), le32(0), Data(count: 16)])
        let strh = cat([Data("auds".utf8), Data(count: 4), le32(0), le16(0), le16(0), le32(0),
                        le32(2), le32(rate * 2), le32(0), le32(rate), le32(sound.count), le32(0xFFFF_FFFF), le32(2), Data(count: 8)])
        let wfx = cat([le16(1), le16(1), le32(rate), le32(rate * 2), le16(2), le16(16)])
        let strl = list("strl", cat([chunk("strh", strh), chunk("strf", wfx)]))
        let hdrl = list("hdrl", cat([chunk("avih", avih), strl]))
        let movi = list("movi", chunk("01wb", sound))
        let idx = chunk("idx1", cat([Data("01wb".utf8), le32(0x10), le32(4), le32(sound.count)]))
        let body = cat([Data("AVI ".utf8), hdrl, movi, idx])
        return cat([Data("RIFF".utf8), le32(body.count), body])
    }

    static func write(_ data: Data, _ name: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("video-containers-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }

    // MARK: Tests

    @Test("The three containers are recognised by name and by their first bytes, and are videos the app attaches")
    func recognised() {
        #expect(SourceType.detect(from: URL(fileURLWithPath: "/x/clip.avi")) == .avi)
        #expect(SourceType.detect(from: URL(fileURLWithPath: "/x/clip.MKV")) == .mkv)
        #expect(SourceType.detect(from: URL(fileURLWithPath: "/x/clip.webm")) == .webm)
        #expect(SourceType.sniffMagicBytes(Self.avi()) == .avi)
        #expect(SourceType.sniffMagicBytes(Self.matroska(docType: "matroska")) == .mkv)
        #expect(SourceType.sniffMagicBytes(Self.matroska(docType: "webm")) == .webm)
        for t in [SourceType.avi, .mkv, .webm] { #expect(t.category == .video) }
        for e in ["avi", "mkv", "webm"] { #expect(SourceType.attachableExtensions.contains(e)) }
        #expect(VideoLoader(transcriber: FixedSpeech()).supportedTypes.isSuperset(of: [.avi, .mkv, .webm]))
    }

    @Test("The Matroska header gives the kind, the length and the tracks")
    func matroskaHeader() {
        let info = MatroskaInfo.parse(Self.matroska(docType: "webm", durationMs: 92_500))
        #expect(info?.docType == "webm")
        #expect(abs((info?.durationSeconds ?? 0) - 92.5) < 0.001)
        #expect(info?.tracks == [MatroskaInfo.Track(kind: "video", codec: "V_VP9"), MatroskaInfo.Track(kind: "audio", codec: "A_OPUS")])
        #expect(MatroskaInfo.parse(Data("not a video".utf8)) == nil)
    }

    @Test("MKV and WebM: kept with what the file says, and a plain line that the sound was not read on this Mac")
    func matroskaKeptWithLine() async throws {
        for (name, doc) in [("talk.mkv", "matroska"), ("talk.webm", "webm")] {
            let url = try Self.write(Self.matroska(docType: doc, durationMs: 92_000), name)
            defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
            let type = SourceType.detect(from: url)
            let ko = try await VideoLoader(transcriber: FixedSpeech()).ingest(fileAt: url, type: type)
            #expect(MediaSoundNotRead.isMarked(ko.content), "\(ko.content)")
            #expect(ko.content.contains("its sound could not be read on this Mac"))
            #expect(ko.content.contains("macOS cannot open the"))
            #expect(ko.content.contains("length 1 min 32 s") && ko.content.contains("audio (A_OPUS)"), "\(ko.content)")
            #expect(!ko.content.contains("The tone was heard"))
            if case .string(let r)? = ko.metadata[MediaSoundNotRead.metadataKey]?.value {
                #expect(r == MediaSoundNotRead.Reason.containerNotOpenable.rawValue)
            } else { Issue.record("no reason recorded") }
            #expect(FileIndexStatus.classify(sourceType: type, chunkCount: 1, soundNotRead: MediaSoundNotRead.isMarked(ko.content)) == .soundNotRead)
        }
    }

    @Test("AVI: macOS opens it; its sound is transcribed, or — when the sound cannot be taken out — the plain line, never a silent placeholder")
    func aviReadOrSaid() async throws {
        let url = try Self.write(Self.avi(), "call.avi")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let ko = try await VideoLoader(transcriber: FixedSpeech()).ingest(fileAt: url, type: .avi)
        #expect(ko.content == "The tone was heard." || ko.content.contains("macOS opened the file but could not take its sound out"),
                "\(ko.content)")
        #expect(!ko.content.contains("transcription unavailable"))
        if case .double(let d)? = ko.metadata["durationSeconds"]?.value { #expect(abs(d - 1) < 0.1) }
        else { Issue.record("no length read from the AVI") }
    }

    @Test("The Sources status: a video whose sound was not read says so; the lifecycle shows it as partly read")
    @MainActor
    func statusLine() {
        #expect(FileIndexStatus.classify(sourceType: .mp4, chunkCount: 1) == .transcribed)
        #expect(FileIndexStatus.classify(sourceType: .mkv, chunkCount: 1, soundNotRead: true) == .soundNotRead)
        #expect(SourceLifecycle.derive(.init(index: .soundNotRead)) == .partial)
        #expect(SourcesView.plainLabel(.soundNotRead) == PlatformWording.device("Sound not read on this Mac"))
        for lang in AppLanguage.allCases where lang != .en {
            let label = L10n.withLanguage(lang) { SourcesView.plainLabel(.soundNotRead) }
            #expect(label != "Sound not read on this Mac", Comment(rawValue: lang.rawValue))
        }
    }
}
