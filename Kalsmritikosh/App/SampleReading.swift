//
//  SampleReading.swift
//  Kalsmritikosh
//
//  2026-12-26 (found porting to iOS, true on the Mac too): in the sample archive the background reader was refused like
//  any import ("the sample case holds only its bundled documents"), so the sample's OWN bundled folder was never read
//  and the sample stayed empty. The rule is about the person's files, not the sample's.
//

import Foundation

enum SampleReading {
    /// Whether the background first read may read `url`: in the sample archive only the sample's own bundled folder;
    /// otherwise when the paid-use rule allows reading (`paidRefusal` false).
    static func mayAutoRead(_ url: URL, sampleActive: Bool, demo: URL?, paidRefusal: Bool) -> Bool {
        if sampleActive {
            guard let demo else { return false }
            return BookmarkStore.identityPath(of: url) == BookmarkStore.identityPath(of: demo)
        }
        return !paidRefusal
    }

    /// The regular files bundled in the sample folder (hidden files skipped, as the reader skips them).
    static func bundledFileCount(at folder: URL) -> Int {
        guard let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey],
                                                          options: [.skipsHiddenFiles]) else { return 0 }
        var n = 0
        for case let url as URL in walker where (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
            n += 1
        }
        return n
    }

    /// The sample's bundled documents in a workspace, so a case made in the sample can bring them in (2026-12-28: a
    /// workspace holds only documents added to it, so in a fresh sample library every new case — Cases ▸ New case or
    /// Professional Jobs — had 0 sources in scope, and the tutorial's "8 sources in scope" never came; on the Mac too).
    /// Done once: nothing happens when the sample folder has no files read yet, or a workspace already holds documents.
    /// Returns the workspace made, or nil.
    static let sampleWorkspaceTitle = "Project Delta (sample)"

    @discardableResult
    static func seedWorkspace(files: FilesRepository, workspaces: WorkspaceRepository, demo: URL) async throws -> UUID? {
        let ids = try await files.idsUnderRoot(demo).compactMap(UUID.init(uuidString:))
        guard !ids.isEmpty else { return nil }
        for ws in try await workspaces.all(includeArchived: false) where try await workspaces.sourceCount(in: ws.id) > 0 {
            return nil
        }
        let ws = Workspace(title: sampleWorkspaceTitle, template: .investigation)
        try await workspaces.upsert(ws)
        try await workspaces.addSources(ids, to: ws.id)
        return ws.id
    }
}
