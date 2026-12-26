//
//  SourceType.swift
//  Kalsmritikosh
//
//  The kinds of source files the system can ingest. Used by every
//  KnowledgeObject so downstream layers never need to inspect the
//  raw file to know what they're dealing with.
//

import Foundation
import UniformTypeIdentifiers

public enum SourceType: String, Codable, CaseIterable, Sendable {
    // Documents
    case pdf, docx, doc, txt, markdown, rtf, odt, epub

    // PAR-008 — structured text: web/data/config/log formats with a
    // deterministic structure we can parse into typed blocks.
    case html, json, xml, log
    /// HOST-1 — Apple property list (binary `bplist00`, XML, or legacy OpenStep).
    /// Its own type, not `.xml`: a binary plist is not XML at all, and the key-path
    /// structure is what makes a host artifact citable.
    case plist
    /// HOST-3 — a Windows event log (EVTX). Its own type rather than an opaque
    /// binary: every record carries an exact written time and record id, which is
    /// what puts a machine's own account of itself on the timeline.
    case eventLog
    /// HOST-4 — Linux login accounting: `utmp` (who was on at acquisition time),
    /// `wtmp` (login/logout/boot history) and `btmp` (FAILED attempts). One type
    /// for all three because they share a single 384-byte record layout; which
    /// file it is — and therefore whether a record is a sign-in or a rejected
    /// attempt — is carried by the filename and resolved in the parser.
    case loginRecord
    /// HOST-4b — shell and REPL history (`.bash_history`, `.zsh_history`,
    /// `fish_history`, `.python_history`, …): what was actually TYPED. Its own
    /// type rather than plain text because three of the four flavours carry
    /// per-command TIMESTAMPS that look like nothing to a text reader, and a
    /// dated command is what places activity on the timeline.
    case shellHistory
    /// HOST-6a — a Windows shortcut (`.lnk`). Its own type because a shortcut is
    /// evidence about a file that may no longer exist: it records the target's
    /// full path, size, volume serial number and DRIVE TYPE, so a `.lnk` in
    /// `Recent` is often the only surviving record that a file was opened from a
    /// particular USB device.
    case shellLink
    /// HOST-6c — `Amcache.hve`: Windows's inventory of executables that have
    /// been PRESENT on the machine, with each one's SHA-1. A registry hive by
    /// format, but its own type because the schema is what makes it evidence —
    /// and because presence must never be read as execution.
    case amcache
    /// HOST-5 — the NTFS master file table (`$MFT`). Its own type because the
    /// MFT survives the files it describes: a deleted file's record keeps its
    /// name, size, parent and four timestamps until the slot is reused, so this
    /// is the one artifact that says what WAS on a disk.
    case masterFileTable
    /// HOST-6b — a Windows jump list (`*.automaticDestinations-ms`,
    /// `*.customDestinations-ms`): the files one application was used to open.
    /// Its own type because the ASSOCIATION between an application and a file is
    /// the fact it adds over a loose shortcut.
    case jumpList
    /// HOST-6d — a Windows prefetch file (`*.pf`). Its own type because it is
    /// the ONE artifact here that evidences EXECUTION: Windows creates it
    /// because it watched the program run, and records a run count plus (on
    /// Windows 8+) the last eight run times.
    case prefetch
    /// HOST-8b — an iOS backup's `Manifest.db`: the SHA-1-to-device-path mapping
    /// without which the backup's 40 000 files are anonymous blobs. Its own type
    /// because the INVENTORY is a distinct forensic fact from the file contents —
    /// it answers what the extraction covered, including what it did not.
    case extractionManifest
    /// HOST-8 — the examiner's chain-of-custody sidecar for an extraction. A
    /// document a person authored, not machine evidence, so it carries the
    /// document category; what makes it special is that it is the ONE artifact
    /// describing where all the others came from.
    case custodyManifest
    /// HOST-7 — Apple's CoreDuet activity store (`knowledgeC.db`): app focus with
    /// durations, device lock/unlock, screen, media, battery. Its own type rather
    /// than plain `.sqlite` because its timestamps are APPLE EPOCH and its rows
    /// only become dated events once a schema-aware parser reads them.
    case knowledgeC
    /// HOST-2 — Windows registry hive (REGF): NTUSER.DAT, UsrClass.dat, SOFTWARE,
    /// SYSTEM, SAM, SECURITY. Usually EXTENSIONLESS, so recognized by filename
    /// pattern and by the "regf" signature.
    case registryHive
    /// DISC-1 — a discussion-platform data export (YouTube Takeout comments,
    /// Discord package, Reddit CSVs, X archive, Telegram JSON, Microsoft Teams
    /// messages.json, Cellebrite UFDR report.xml, Twitch chat, saved forum threads). One type for all of them: the platform is decided by
    /// a mapper reading the CONTENT, because export filenames like `comments.csv`
    /// are not unique to any platform.
    case discussionExport

    // PAR-009 — a generic read-only SQLite database (rows cite db/table/key).
    case sqlite

    // Spreadsheets
    case xlsx, xls, csv, ods

    // Presentations
    case pptx, ppt, keynote
    /// Apple Pages and Numbers (iWork 2013+ single-file documents) — read by IWorkText behind "More file types" (release
    /// list A2, 2026-12-21); before, a .pages / .numbers file was sniffed as a ZIP and unpacked as an archive.
    case pages, numbers

    // Email
    case mbox, pst, eml, msg, appleMail, nsf
    /// Outlook for Mac archive (a ZIP of per-message XML records) — mailin's OLM reader, ported 2026-12-21.
    case olm

    // Images
    case png, jpg, heic, tiff, webp

    // Audio — mp3/wav/m4a/aac plus mobile/voice-note containers that
    // AVFoundation decodes natively (aiff, caf, flac, AAC-in-3GP).
    case mp3, wav, m4a, aac, aiff, caf, flac, threegp

    // Video. Owner 2026-12-12: AVI, Matroska (.mkv) and WebM are recognised and read the same way as MP4/MOV where
    // macOS can open them (AVFoundation opens AVI; it cannot open Matroska or WebM: those are kept with what the app can
    // read of the file itself — its kind, length and tracks — and a plain line that their sound was not read on this Mac).
    case mp4, mov, avi, mkv, webm

    // Archives
    case zip, rar, sevenZip

    // Phase K — chat + browser ingest. Each maps to a dedicated
    // loader that knows how to read the source's schema (SQLite for
    // imessage / browser history; structured text for chat exports).
    case imessage
    case safariHistory
    case chromeHistory
    case chatExport

    // Fallback
    case unknown

    /// Best-effort detection from a file URL.
    /// USF-001.1 — the canonical filename / path PATTERN detector (Phase K), separated so a
    /// single authoritative detector can order pattern → magic bytes → declared extension →
    /// unknown. Returns nil when no meaningful pattern matches (chat.db lives at
    /// ~/Library/Messages/chat.db; History.db is Safari; bare "History" is Chrome's profile DB).
    public nonisolated static func detectPathPattern(from url: URL) -> SourceType? {
        let name = url.lastPathComponent.lowercased()
        let path = url.path.lowercased()
        if name == "chat.db" || path.contains("/library/messages/") { return .imessage }
        if name == "history.db" || path.contains("/library/safari/history") { return .safariHistory }
        if name == "history"
            && (path.contains("/google/chrome/") || path.contains("/brave-browser/")
                || path.contains("/microsoft/edge/") || path.contains("/arc/user data/")) {
            return .chromeHistory
        }
        // R2 (2026-12-06): the file inside a WhatsApp export is "_chat.txt"; Android names it "WhatsApp Chat - Name.txt".
        if name.hasPrefix("whatsapp chat") || name.hasPrefix("_chat ") || name == "_chat.txt"
            || name.contains("signal-") || name.contains("slack-export") {
            return .chatExport
        }
        // HOST-2 — Windows registry hives are extensionless with fixed names, so
        // the filename IS the signal. `.dat` would otherwise fall through to
        // `.unknown` and `SOFTWARE`/`SYSTEM`/`SAM` have no extension at all.
        // Transaction logs (.LOG1/.LOG2) and backups (.SAV) are deliberately not
        // claimed here: they are not whole hives and would decode as corrupt.
        // HOST-6c — before the generic hive check: Amcache IS a hive, and
        // reading it as one would dump its keys without the schema that makes
        // them mean anything.
        if name == "amcache.hve" { return .amcache }
        // E-mail and attachments (2026-12-21) — Apple Mail's "Export Mailbox…" writes a FOLDER "Name.mbox" holding a
        // file called "mbox" (no extension) beside a table_of_contents; the folder walk reaches the file, whose name
        // alone says nothing. The folder's own name does.
        if name == "mbox", url.deletingLastPathComponent().pathExtension.lowercased() == "mbox" { return .mbox }
        // HOST-5 — `$MFT` is extensionless, and examiners routinely export it
        // as `$MFT`, `mft` or `C.$MFT`. Also matched: the `.mft` extension some
        // tools add.
        if Self.masterFileTableNames.contains(name) { return .masterFileTable }
        if Self.registryHiveNames.contains(name) { return .registryHive }
        // HOST-4 — Linux login accounting is extensionless with fixed names, and
        // the name is ALSO what says whether a record is a sign-in (wtmp) or a
        // rejected attempt (btmp), so it is never guessed from content here.
        // Rotated logs keep their meaning: wtmp.1, btmp.2 …
        if Self.isLoginAccountingName(name) { return .loginRecord }
        // HOST-4b — shell history. Named exactly, never by pattern: `history`
        // alone is the browser artifact above, and a `.txt` export of a history
        // is a text document about the file rather than the file.
        if Self.shellHistoryNames.contains(name) { return .shellHistory }
        // HOST-7 — must precede the `.db` extension mapping, or the activity store
        // reads as a generic SQLite file and its Apple-epoch dates stay numbers.
        if name == "knowledgec.db" || path.contains("/coreduet/knowledge/") { return .knowledgeC }
        // HOST-8 — must precede the `.json` extension mapping, or the chain of
        // custody reads as an ordinary JSON document and never reaches the ledger
        // as custody.
        if CustodyRecord.manifestNames.contains(name) { return .custodyManifest }
        // HOST-8b — before the `.db` mapping, or the one file that makes the
        // backup readable is itself read as an anonymous database.
        if name == IOSBackupManifest.manifestName { return .extractionManifest }
        // DISC-1 — discussion exports. Ambiguous names (comments.csv, messages.json)
        // are claimed ONLY inside a recognizable export tree, so an ordinary
        // spreadsheet named comments.csv stays a CSV. Unambiguous names stand alone.
        if Self.discussionExportPathMarkers.contains(where: { path.contains($0) }),
           Self.discussionExportNames.contains(name) {
            return .discussionExport
        }
        if Self.unambiguousDiscussionExportNames.contains(name) { return .discussionExport }
        return nil
    }

    /// `utmp` / `wtmp` / `btmp`, their BSD/Solaris `*x` spellings, and rotated
    /// copies (`wtmp.1`, `btmp.2`). A rotated log is the same evidence, so the
    /// numeric suffix is allowed — but nothing else is, because `wtmpdump.txt` is
    /// a TEXT report about the file, not the file, and must stay a text document.
    nonisolated static func isLoginAccountingName(_ lowercasedName: String) -> Bool {
        let parts = lowercasedName.split(separator: ".", omittingEmptySubsequences: false)
        guard let base = parts.first, loginAccountingBaseNames.contains(String(base)) else {
            return false
        }
        let suffixes = parts.dropFirst()
        return suffixes.isEmpty || suffixes.allSatisfy { $0.allSatisfy(\.isNumber) && !$0.isEmpty }
    }

    /// Names an exported master file table arrives under. Exact, because "mft"
    /// is short enough to collide with ordinary filenames if matched loosely.
    nonisolated static let masterFileTableNames: Set<String> = [
        "$mft", "mft", "$mft.copy0", "$mft.raw", "c.$mft", "$mft.bin", "mft.bin"
    ]

    /// The history files whose LINES are commands. Deliberately exact and
    /// deliberately short: `.lesshst` and `.viminfo` are editor state rather
    /// than commands, and bare `history` belongs to the browser lane.
    nonisolated static let shellHistoryNames: Set<String> = [
        ".bash_history", ".sh_history", ".zsh_history", ".zhistory", ".histfile",
        ".ksh_history", ".ash_history", ".dash_history", "fish_history",
        ".python_history", ".node_repl_history", ".mysql_history",
        ".psql_history", ".sqlite_history", ".rediscli_history", ".irb_history",
        "bash_history", "zsh_history"   // the leading dot is routinely lost in an export
    ]

    nonisolated static let loginAccountingBaseNames: Set<String> = [
        "utmp", "wtmp", "btmp", "utmpx", "wtmpx", "btmpx"
    ]

    /// The canonical Windows hive filenames, lowercased. NTUSER.DAT is per-user
    /// (desktop/Explorer activity); UsrClass.dat holds shell bags; the rest are
    /// machine-wide under %SystemRoot%\System32\config.
    nonisolated static let registryHiveNames: Set<String> = [
        "ntuser.dat", "usrclass.dat", "software", "system", "sam", "security",
        "default", "components", "bcd-template", "drivers", "elam"
    ]

    /// Directory markers that identify an export tree. Present in the paths the
    /// platforms themselves produce.
    nonisolated static let discussionExportPathMarkers: [String] = [
        "/takeout/", "/youtube and youtube music/", "/my activity/",
        "/messages/", "/discord/", "/reddit/", "/twitch/",
        "/your_instagram_activity/", "/your_facebook_activity/", "/live chats/", "/comments/"
    ]
    /// Generic names that are only a discussion export inside such a tree.
    nonisolated static let discussionExportNames: Set<String> = [
        "comments.csv", "live-chats.csv", "posts.csv", "messages.csv",
        "watch-history.json", "search-history.json", "messages.json",
        "my-comments.html", "my-live-chat-messages.html",
        // Reddit writes these at the export root; Discord writes messages.json /
        // messages.csv under messages/c<channel id>/.
        "statistics.csv", "chat_history.json"
    ]
    /// Names no other artifact uses, so path context is unnecessary.
    nonisolated static let unambiguousDiscussionExportNames: Set<String> = [
        "tweets.js", "direct-messages.js", "note-tweet.js"
    ]

    public nonisolated static func detect(from url: URL) -> SourceType {
        // Phase K path/filename patterns take priority over the extension.
        if let pattern = detectPathPattern(from: url) { return pattern }
        switch url.pathExtension.lowercased() {
        case "pdf": return .pdf
        case "docx": return .docx
        case "doc": return .doc
        case "txt": return .txt
        case "md", "markdown": return .markdown
        case "rtf": return .rtf
        case "odt": return .odt
        case "epub": return .epub
        case "html", "htm", "xhtml": return .html
        case "json", "jsonl", "ndjson": return .json
        // Release list A7 (2026-12-22): an SVG picture is XML; the XML reader reads only the text it shows (SVG mode).
        case "xml", "svg": return .xml
        case "plist": return .plist
        case "log": return .log
        case "journal", "journal~": return .log   // Unified path SRC-12 (owner 2026-11-22, round 2) — not tested yet: binary systemd journal.
        case "sqlite", "sqlite3", "db": return .sqlite
        case "xlsx": return .xlsx
        case "xls": return .xls
        case "csv": return .csv
        case "ods": return .ods
        case "pptx": return .pptx
        case "ppt": return .ppt
        case "key": return .keynote
        case "pages": return .pages
        case "numbers": return .numbers
        case "mbox": return .mbox
        // E-mail and attachments (2026-12-21): an Outlook offline store (.ost) is the same NDB/LTP format as a .pst —
        // including Outlook 2013's 4 KiB-page variant, which MSPSTSpecReader reads (ported from mailin).
        case "pst", "ost": return .pst
        case "eml": return .eml
        case "msg": return .msg
        case "emlx": return .appleMail
        case "nsf": return .nsf
        case "olm": return .olm
        // E-mail and attachments (2026-12-21): a calendar invitation (iCalendar, text/calendar) and a contact card
        // (vCard) are plain text with a vocabulary of their own — read as text, their lines cited by row.
        case "ics", "vcs", "ifb", "vcf": return .txt
        case "evtx": return .eventLog
        case "lnk": return .shellLink
        case "mft": return .masterFileTable
        case "automaticdestinations-ms", "customdestinations-ms": return .jumpList
        case "pf": return .prefetch
        case "png": return .png
        case "jpg", "jpeg": return .jpg
        case "heic": return .heic
        case "tiff", "tif": return .tiff
        case "webp": return .webp
        // R3 (2026-12-06): Image I/O reads GIF and BMP as it reads PNG; the file keeps its own name and extension.
        case "gif", "bmp": return .png
        case "mp3": return .mp3
        case "wav": return .wav
        case "m4a": return .m4a
        case "aac": return .aac
        case "aiff", "aif", "aifc": return .aiff
        case "caf": return .caf
        case "flac": return .flac
        case "3gp", "3gpp": return .threegp
        case "mp4", "m4v": return .mp4   // R3: .m4v is the MPEG-4 container AVFoundation reads
        case "mov": return .mov
        case "avi": return .avi
        case "mkv": return .mkv
        case "webm": return .webm
        case "zip": return .zip
        // E-6 — a Cellebrite UFDR is a plain ZIP (report.xml + extracted media), so
        // it expands as a container and its report.xml routes to the discussion
        // lane by content. No decryption, no acquisition — the report as produced.
        case "ufdr": return .zip
        case "rar": return .rar
        case "7z": return .sevenZip
        default: return .unknown
        }
    }

    /// Content-based fallback for when the filename has no (or an unknown)
    /// extension — reads leading magic bytes. Used by the ingest path only when
    /// `detect(from:)` returns `.unknown` (e.g. an email attachment named as a
    /// bare hash). OLE2 (.doc/.xls/.ppt) is intentionally NOT sniffed here —
    /// magic bytes can't tell those apart without parsing the CFB directory, so
    /// we leave them to the MIME-type mapping rather than risk mis-routing.
    public nonisolated static func sniffMagicBytes(_ data: Data) -> SourceType? {
        let b = [UInt8](data.prefix(16))
        guard b.count >= 4 else { return nil }
        func has(_ sig: [UInt8]) -> Bool { b.count >= sig.count && Array(b.prefix(sig.count)) == sig }
        if has([0xFF, 0xD8, 0xFF]) { return .jpg }
        if has([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) { return .png }
        if has([0x25, 0x50, 0x44, 0x46]) { return .pdf }                       // %PDF
        if has([0x49, 0x49, 0x2A, 0x00]) || has([0x4D, 0x4D, 0x00, 0x2A]) { return .tiff }
        if has([0x52, 0x49, 0x46, 0x46]), b.count >= 12,
           Array(b[8..<12]) == [0x57, 0x45, 0x42, 0x50] { return .webp }        // RIFF....WEBP
        if has([0x52, 0x49, 0x46, 0x46]), b.count >= 12,
           Array(b[8..<12]) == [0x41, 0x56, 0x49, 0x20] { return .avi }         // RIFF....AVI
        // EBML (Matroska / WebM): the header's DocType says which.
        if has([0x1A, 0x45, 0xDF, 0xA3]) { return MatroskaInfo.docType(in: data) == "webm" ? .webm : .mkv }
        // USF-M2 — unambiguous archive signatures precede the ZIP check. An extensionless RAR/7z is
        // classified correctly even though USF-M2 cannot yet DECODE its contents (honest unsupported).
        if has([0x52, 0x61, 0x72, 0x21, 0x1A, 0x07]) { return .rar }           // "Rar!\x1A\x07" (RAR4 + RAR5)
        if has([0x37, 0x7A, 0xBC, 0xAF, 0x27, 0x1C]) { return .sevenZip }      // "7z\xBC\xAF\x27\x1C"
        // ZIP container (also docx/xlsx/pptx/odt/ods/epub). USF-M2 disambiguates the compound-container
        // subtype at intake via `zipSubtype(forDeclaredExtension:)` (magic stays the detection basis).
        if has([0x50, 0x4B, 0x03, 0x04]) { return .zip }
        // "SQLite format 3\0" — a generic SQLite database (PAR-009).
        if has([0x53, 0x51, 0x4C, 0x69, 0x74, 0x65]) { return .sqlite }   // "SQLite"
        // HOST-1 — "bplist00": a binary property list. Host artifacts are routinely
        // extensionless or oddly named, so magic bytes are the reliable signal.
        if has([0x62, 0x70, 0x6C, 0x69, 0x73, 0x74]) { return .plist }    // "bplist"
        // HOST-2 — "regf": a Windows registry hive, whatever the examiner named it.
        if has([0x72, 0x65, 0x67, 0x66]) { return .registryHive }         // "regf"
        // HOST-3 — "ElfFile": a Windows event log, however it was renamed.
        if has([0x45, 0x6C, 0x66, 0x46, 0x69, 0x6C, 0x65]) { return .eventLog }   // "ElfFile"
        // Unified path SRC-12 (owner 2026-11-22, round 2) — not tested yet. "LPKSHHRH": a binary systemd journal,
        // read by the log lane (JournaldReader) — formats die at ingestion, so no new source type.
        if has(Array("LPKSHHRH".utf8)) { return .log }
        // HOST-6a — a Windows shortcut: header size 0x4C followed by the shell
        // link class id. Sixteen bytes of it are already unambiguous, and a
        // renamed `.lnk` is routine in an extraction.
        if has([0x4C, 0x00, 0x00, 0x00] + Array(ShellLinkReader.linkCLSID.prefix(12))) {
            return .shellLink
        }
        // HOST-6d — prefetch: the version tag then "SCCA" at offset 4, or the
        // "MAM" container Windows 10 wraps it in. Renamed evidence stays found.
        if b.count >= 8, Array(b[4..<8]) == Array("SCCA".utf8) { return .prefetch }
        if has([0x4D, 0x41, 0x4D, 0x04]) { return .prefetch }
        return nil
    }

    /// L2 — a TEXT format recognised from its leading bytes, for a file with no
    /// usable extension (an e-mail part saved as "attachment-7B4395C2"). Only
    /// unambiguous openers are claimed; readable text with no opener is `.txt`;
    /// bytes that are not text return nil. Runs only after the extension check
    /// has failed, so it can never take a file away from a recognised format.
    public nonisolated static func sniffTextSignature(_ head: Data) -> SourceType? {
        guard !head.isEmpty else { return nil }
        var bytes = Array(head.prefix(4_096))
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { bytes.removeFirst(3) }
        guard let text = String(bytes: bytes, encoding: .utf8) ?? String(bytes: bytes, encoding: .isoLatin1) else { return nil }
        let trimmed = text.drop { $0.isWhitespace }
        let lower = String(trimmed.prefix(64)).lowercased()
        if lower.hasPrefix("<!doctype html") || lower.hasPrefix("<html") { return .html }
        if lower.hasPrefix("<?xml") || lower.hasPrefix("<svg") { return .xml }
        if lower.hasPrefix("{\\rtf") { return .rtf }
        if lower.hasPrefix("from ") && lower.contains("@") { return .mbox }
        if lower.hasPrefix("return-path:") || lower.hasPrefix("received:") || lower.hasPrefix("delivered-to:")
            || lower.hasPrefix("from:") || lower.hasPrefix("mime-version:") { return .eml }
        // P1.7 — any RFC 822-style HEADER BLOCK is a message: a returned
        // original opens with "DKIM-Signature:" or "ARC-Seal:", a delivery
        // report with "Reporting-MTA:". Generic test: the opening lines are
        // mostly `Name: value` and include a known mail header.
        if Self.looksLikeMailHeaderBlock(String(trimmed.prefix(2_048))) { return .eml }
        if lower.hasPrefix("{") || lower.hasPrefix("[") { return .json }
        // Plain text: no NUL bytes, almost no control characters.
        let nulls = bytes.filter { $0 == 0 }.count
        let controls = bytes.filter { $0 < 0x09 || ($0 > 0x0D && $0 < 0x20) }.count
        guard nulls == 0, Double(controls) / Double(max(bytes.count, 1)) < 0.02 else { return nil }
        return .txt
    }

    nonisolated static let mailHeaderNames: Set<String> = [
        "received", "from", "to", "cc", "subject", "date", "message-id", "dkim-signature",
        "arc-seal", "arc-message-signature", "authentication-results", "return-path",
        "reporting-mta", "final-recipient", "action", "status", "diagnostic-code",
        "content-type", "mime-version", "x-received", "x-google-smtp-source",
    ]

    /// ≥3 of the first 12 unfolded lines are `Name: value` headers, the first
    /// line is one, and at least one name is a known mail header.
    nonisolated static func looksLikeMailHeaderBlock(_ text: String) -> Bool {
        let lines = text.replacingOccurrences(of: "\r", with: "")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !($0.first?.isWhitespace ?? false) }   // skip folded continuations
            .prefix(12)
        func headerName(_ line: Substring) -> String? {
            guard let colon = line.firstIndex(of: ":") else { return nil }
            let name = line[..<colon]
            guard !name.isEmpty, name.count <= 40,
                  name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" }) else { return nil }
            return name.lowercased()
        }
        guard let first = lines.first, headerName(first) != nil else { return false }
        let names = lines.compactMap(headerName)
        return names.count >= 3 && names.contains(where: mailHeaderNames.contains)
    }

    /// USF-M2 §1 — compound-container disambiguation. A DOCX/XLSX/PPTX/ODT/ODS/EPUB is itself a ZIP,
    /// so `sniffMagicBytes` reports `.zip` for all of them. The declared extension selects the logical
    /// container SUBTYPE (it is NOT proof the package will parse — the parser still validates it).
    /// A `.zip`/unknown extension on ZIP magic stays `.zip`. Detection basis remains `.magicBytes`.
    public nonisolated static func zipSubtype(forDeclaredExtension ext: String) -> SourceType {
        switch ext.lowercased() {
        case "docx": return .docx
        case "xlsx": return .xlsx
        case "pptx": return .pptx
        case "odt":  return .odt
        case "ods":  return .ods
        case "epub": return .epub
        // An Outlook for Mac archive is a ZIP: read as a mailbox, never expanded as an archive.
        case "olm":  return .olm
        // iWork documents are ZIPs too: read as the document they are (or kept, with "More file types" off), never unpacked.
        case "key":  return .keynote
        case "pages": return .pages
        case "numbers": return .numbers
        default:     return .zip
        }
    }

    public nonisolated var category: Category {
        switch self {
        case .pdf, .docx, .doc, .txt, .markdown, .rtf, .odt, .epub, .pages,
             .html, .json, .xml, .log, .sqlite, .plist, .custodyManifest: return .document
        case .registryHive, .knowledgeC, .extractionManifest, .eventLog,
             .loginRecord, .shellHistory, .shellLink, .amcache,
             .masterFileTable, .jumpList, .prefetch: return .hostArtifact
        // People talking — the same ontological shape as a chat thread, which is
        // what FactTypeClassifier already treats as a conversation between people.
        case .discussionExport: return .chat
        case .xlsx, .xls, .csv, .ods, .numbers: return .spreadsheet
        case .pptx, .ppt, .keynote: return .presentation
        case .mbox, .pst, .eml, .msg, .appleMail, .nsf, .olm: return .email
        case .png, .jpg, .heic, .tiff, .webp: return .image
        case .mp3, .wav, .m4a, .aac, .aiff, .caf, .flac, .threegp: return .audio
        case .mp4, .mov, .avi, .mkv, .webm: return .video
        case .zip, .rar, .sevenZip: return .archive
        case .imessage, .chatExport: return .chat
        case .safariHistory, .chromeHistory: return .browserHistory
        case .unknown: return .unknown
        }
    }

    public enum Category: String, Codable, Sendable {
        case document, spreadsheet, presentation, email, image, audio, video,
             archive, chat, browserHistory, unknown
        /// HOST-* — machine/OS evidence rather than a document a person wrote:
        /// registry hives, event logs, filesystem metadata. Processed like a
        /// document (immediate, text + structure), but semantically it is a record
        /// OF the machine, which matters when attributing a fact to a person.
        case hostArtifact
    }
}

// MARK: - Attachable formats (user-initiated attach → ingest → answer)

public extension SourceType {
    /// The file extensions a user may ATTACH for on-demand ingest — every format
    /// the app extracts content from. Legacy-binary Office (.doc/.xls/.ppt) and
    /// Outlook mail (.msg/.pst) are INCLUDED (owner decision 2026-08-20): their
    /// loaders do extract real content, though the legacy-binary ones can be
    /// partial. RAR and 7z are read through the system libarchive (IN-24, round 2).
    /// Still excluded are the true no-read stubs — .nsf and Keynote (decoder pending) — and the path-pattern chat/browser DBs, which
    /// aren't hand-picked documents.
    nonisolated static let attachableExtensions: [String] = [
        // Documents (incl. legacy .doc — partial OLE2 extraction)
        "pdf", "docx", "doc", "txt", "md", "markdown", "rtf", "odt", "epub",
        "html", "htm", "xhtml", "json", "jsonl", "ndjson", "xml", "plist", "log",
        "ics", "vcs", "ifb", "vcf",
        "sqlite", "sqlite3", "db",
        // Spreadsheets (incl. legacy .xls — partial OLE2 extraction)
        "xlsx", "xls", "csv", "ods",
        // Presentations (incl. legacy .ppt — partial; Keynote omitted, stub)
        "pptx", "ppt",
        // Email (incl. Outlook .msg / .pst)
        "mbox", "eml", "emlx", "msg", "pst", "ost", "olm",
        // Images
        "png", "jpg", "jpeg", "heic", "tiff", "tif", "webp", "gif", "bmp",
        // Audio
        "mp3", "wav", "m4a", "aac", "aiff", "aif", "aifc", "caf", "flac", "3gp", "3gpp",
        // Video
        "mp4", "m4v", "mov", "avi", "mkv", "webm",
        // Archives (incl. a Cellebrite .ufdr report, which is a ZIP)
        "zip", "ufdr",
        // Unified path IN-24 (owner 2026-11-22, round 2) — not tested yet. RAR and 7z through the system libarchive.
        "rar", "7z",
    ]

    /// The attachable set as `UTType`s for SwiftUI `.fileImporter` /
    /// `NSOpenPanel.allowedContentTypes` (unknown extensions are dropped).
    nonisolated static var attachableContentTypes: [UTType] {
        attachableExtensions.compactMap { UTType(filenameExtension: $0) }
    }

    /// One-line, human-readable summary of the supported formats for tooltips.
    nonisolated static let attachableSummary =
        "PDF, Word (.doc/.docx), Excel (.xls/.xlsx), CSV, PowerPoint (.ppt/.pptx), RTF, ODT, EPUB, HTML, JSON, XML, text & logs, SQLite, email (.mbox/.eml/.msg/.pst/.ost/.olm), images, audio and video, ZIP, RAR and 7z archives and Cellebrite .ufdr reports."
}
