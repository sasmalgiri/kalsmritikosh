//
//  SampleReadingTests.swift
//  KalsmritikoshTests
//
//  The sample archive reads its own bundled folder and nothing else (2026-12-26: it was refused like any import and
//  stayed empty).
//

import Testing
import Foundation
@testable import Kalsmritikosh

struct SampleReadingTests {
    private let demo = URL(fileURLWithPath: "/tmp/App.app/Fixtures/ProjectDelta")

    @Test("In the sample the bundled folder is read, even though imports are refused there")
    func sampleReadsItsOwnFolder() {
        #expect(SampleReading.mayAutoRead(demo, sampleActive: true, demo: demo, paidRefusal: true))
        #expect(SampleReading.mayAutoRead(URL(fileURLWithPath: "/tmp/App.app/Fixtures/ProjectDelta/"),
                                          sampleActive: true, demo: demo, paidRefusal: true))
    }

    @Test("In the sample any other folder stays refused, and nothing is read without the bundled folder")
    func sampleRefusesOtherFolders() {
        #expect(!SampleReading.mayAutoRead(URL(fileURLWithPath: "/Users/someone/Documents/Case"),
                                           sampleActive: true, demo: demo, paidRefusal: false))
        #expect(!SampleReading.mayAutoRead(demo, sampleActive: true, demo: nil, paidRefusal: false))
    }

    @Test("Outside the sample the paid-use rule decides, as before")
    func outsideSamplePaidRuleDecides() {
        let mine = URL(fileURLWithPath: "/Users/someone/Documents/Case")
        #expect(SampleReading.mayAutoRead(mine, sampleActive: false, demo: nil, paidRefusal: false))
        #expect(!SampleReading.mayAutoRead(mine, sampleActive: false, demo: nil, paidRefusal: true))
    }

    private func rig() async throws -> (FilesRepository, WorkspaceRepository) {
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("sample-ws-\(UUID().uuidString).sqlite")
        let db = try Database(url: url)
        try await SchemaMigrations.migrate(db)
        return (FilesRepository(database: db), WorkspaceRepository(database: db))
    }

    @Test("The sample's read documents go into one sample workspace, once")
    func seedsTheSampleWorkspace() async throws {
        let (files, workspaces) = try await rig()
        let ids = [UUID(), UUID(), UUID()]
        for id in ids {
            try await files.upsert(FileRecord(id: id, url: demo.appendingPathComponent("\(id).md"), sourceType: .txt))
        }
        try await files.upsert(FileRecord(url: URL(fileURLWithPath: "/Users/someone/Documents/mine.md"), sourceType: .txt))
        let made = try await SampleReading.seedWorkspace(files: files, workspaces: workspaces, demo: demo)
        let ws = try #require(made)
        #expect(Set(try await workspaces.sourceIDs(in: ws)) == Set(ids))
        #expect(try await workspaces.all(includeArchived: false).first?.title == SampleReading.sampleWorkspaceTitle)
        // Again: a workspace already holds documents, so nothing more is made.
        #expect(try await SampleReading.seedWorkspace(files: files, workspaces: workspaces, demo: demo) == nil)
        #expect(try await workspaces.count() == 1)
    }

    @Test("Nothing is made before the sample folder has been read")
    func noWorkspaceBeforeReading() async throws {
        let (files, workspaces) = try await rig()
        #expect(try await SampleReading.seedWorkspace(files: files, workspaces: workspaces, demo: demo) == nil)
        #expect(try await workspaces.count() == 0)
    }

    @Test("The bundled folder's files are counted as the reader sees them (hidden files skipped), so a half-read sample is read again")
    func countsBundledFiles() throws {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("sample-count-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("sub"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        for name in ["a.md", "b.eml", "sub/c.md", ".DS_Store"] {
            try Data("x".utf8).write(to: dir.appendingPathComponent(name))
        }
        #expect(SampleReading.bundledFileCount(at: dir) == 3)
        #expect(SampleReading.bundledFileCount(at: dir.appendingPathComponent("missing")) == 0)
    }

    @Test("The bundled Project Delta sample holds its eight documents")
    func bundledSampleHasEight() throws {
        let demo = try #require(DemoArchive.url())
        #expect(SampleReading.bundledFileCount(at: demo) == 8)
    }
}
