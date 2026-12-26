//
//  LoaderRegistry.swift
//  Kalsmritikosh
//
//  Maps SourceType to the right Ingestor. Adding a new loader is a
//  one-line registration. Used by IngestCoordinator to fan out files
//  to the correct parser.
//

import Foundation

public struct LoaderRegistry: Sendable {
    private var loaders: [SourceType: any Ingestor] = [:]
    private let unknownFallback: any Ingestor

    public nonisolated init(unknownFallback: any Ingestor = TextLoader()) {
        self.unknownFallback = unknownFallback
    }

    /// Default registry built from the always-on loaders only. The
    /// optional chat + browser loaders are added by
    /// `standard(flags:)` when the corresponding feature flag is
    /// enabled. App Store builds initialize via the parameterless
    /// `standard()` so the optional loaders are absent until the
    /// user opts in via Settings.
    @MainActor public static func standard() -> LoaderRegistry {
        var r = LoaderRegistry()
        r.register(TextLoader())
        r.register(PDFLoader(ocr: VisionOCR()))
        r.register(DocxLoader())
        r.register(SpreadsheetLoader())
        r.register(PresentationLoader())
        r.register(IWorkLoader())
        r.register(EpubLoader())
        r.register(EmailLoader())
        r.register(ImageLoader(ocr: VisionOCR()))
        r.register(AudioLoader(transcriber: SpeechTranscriber()))
        r.register(VideoLoader(transcriber: SpeechTranscriber()))
        r.register(ArchiveLoader())
        // R5 (2026-12-06): the same format readers the production registry has (UniversalParserRegistryBuilder), so a side
        // tool (Convert) reads a plist, a registry hive, a SQLite database or a Windows artifact the way the pipeline does.
        r.register(PlistLoader()); r.register(RegistryHiveLoader()); r.register(SQLiteLoader())
        r.register(DiscussionExportLoader()); r.register(CustodyManifestLoader())
        r.register(EVTXLoader()); r.register(UtmpLoader()); r.register(ShellLinkLoader()); r.register(AmcacheLoader())
        r.register(MFTLoader()); r.register(JumpListLoader()); r.register(PrefetchLoader())
        return r
    }

    /// Phase L — registry built with flag-gated optional loaders.
    /// AppState calls this once at boot, passing the current
    /// FeatureFlags snapshot. Disabled loaders are simply not
    /// registered, so a file matching their detection pattern
    /// (chat.db, History.db) falls back to the unknownFallback
    /// (TextLoader) — i.e. it's read as raw text, no Messages /
    /// browser API access attempted.
    @MainActor public static func standard(
        iMessageEnabled: Bool,
        browserHistoryEnabled: Bool,
        chatExportEnabled: Bool
    ) -> LoaderRegistry {
        var r = standard()
        if iMessageEnabled {
            r.register(IMessageLoader())
        }
        if browserHistoryEnabled {
            r.register(BrowserHistoryLoader())
        }
        if chatExportEnabled {
            r.register(ChatExportLoader())
        }
        return r
    }

    public nonisolated mutating func register(_ loader: any Ingestor) {
        for t in loader.supportedTypes { loaders[t] = loader }
    }

    public nonisolated func loader(for type: SourceType) -> any Ingestor {
        loaders[type] ?? unknownFallback
    }
}
