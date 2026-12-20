//
//  CJKSearchGrams.swift
//  Kalsmritikosh
//
//  Format coverage D4 (owner 2026-12-21, "fix all") — Chinese and Japanese words inside a sentence could not be found by
//  keyword search. `chunks_fts` uses the unicode61 tokenizer, which makes a whole run of Chinese, Japanese, Korean or Thai
//  characters (written without spaces) ONE token, so a name inside a sentence (佐藤花子, 李娜) never matched; a title alone on
//  its line did.
//
//  The CJK index (v239, `chunks_cjk_fts`) holds, for each passage that has such characters, every run of them as
//  overlapping character pairs ("王伟向李娜" → 王伟 伟向 向李 李娜 娜), so any word of two or more characters inside a run is a
//  phrase of pairs, and a single character is a prefix. The pairs are made by the SQL function `kals_cjk_grams`, registered
//  on every connection the `Database` actor opens, and called by the v239 triggers on `chunks` (the same write path as
//  `chunks_fts`: ingest, shard merge, supersession). Deleting a passage removes its pairs through a trigger that needs no
//  function, so an erasure never depends on it. Queries make the same pairs in Swift (`FTSQuerySanitizer.cjk*`).
//

import Foundation
import SQLCipher

public nonisolated enum CJKSearchGrams {

    /// Characters written without spaces between words: CJK ideographs (with extensions and compatibility forms), kana
    /// (with half-width), Hangul, Thai and Lao — with the marks that belong to them.
    public static func isRunScalar(_ s: Unicode.Scalar) -> Bool {
        let v = s.value
        switch v {
        case 0x0E00...0x0EFF: return true                     // Thai, Lao
        case 0x1100...0x11FF, 0x3130...0x318F, 0xAC00...0xD7AF: return true   // Hangul
        case 0x3040...0x30FF, 0x31F0...0x31FF, 0xFF66...0xFF9F: return true   // kana
        case 0x3005, 0x3006, 0x3007: return true              // 々 〆 〇
        case 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF, 0x20000...0x2FFFF: return true   // ideographs
        default: return false
        }
    }

    /// The SQL GLOB pattern of a text holding at least one such character (code-point ranges, as SQLite's GLOB reads
    /// them). Used by the v239 triggers and backfill, so only those passages are indexed.
    public static let globPattern =
        "*[\u{0E00}-\u{0EFF}\u{1100}-\u{11FF}\u{3005}-\u{3007}\u{3040}-\u{30FF}\u{3130}-\u{318F}\u{31F0}-\u{31FF}\u{3400}-\u{4DBF}\u{4E00}-\u{9FFF}\u{AC00}-\u{D7AF}\u{F900}-\u{FAFF}\u{FF66}-\u{FF9F}\u{20000}-\u{2FFFF}]*"

    /// The maximal runs of such characters in `text`, in order.
    public static func runs(_ text: String) -> [[Unicode.Scalar]] {
        var out: [[Unicode.Scalar]] = []
        var current: [Unicode.Scalar] = []
        for s in text.unicodeScalars {
            if isRunScalar(s) {
                current.append(s)
            } else if !current.isEmpty {
                out.append(current)
                current = []
            }
        }
        if !current.isEmpty { out.append(current) }
        return out
    }

    /// The pairs of one run, in order ("佐藤花子" → 佐藤 藤花 花子); a one-character run is that character.
    public static func pairs(_ run: [Unicode.Scalar]) -> [String] {
        guard run.count >= 2 else { return run.map { String(Character($0)) } }
        var out: [String] = []
        out.reserveCapacity(run.count - 1)
        for i in 0..<(run.count - 1) {
            var s = String.UnicodeScalarView()
            s.append(run[i])
            s.append(run[i + 1])
            out.append(String(s))
        }
        return out
    }

    /// What the index holds for `text`: each run's pairs followed by its last character (so a one-character search, a
    /// prefix, also finds a run's final character), runs separated by spaces. Empty when the text has no such character.
    public static func grams(_ text: String) -> String {
        var tokens: [String] = []
        for run in runs(text) {
            tokens.append(contentsOf: pairs(run))
            if run.count >= 2, let last = run.last { tokens.append(String(Character(last))) }
        }
        return tokens.joined(separator: " ")
    }

    /// The SQL function's name (the v239 triggers call it).
    public static let functionName = "kals_cjk_grams"

    /// Register `kals_cjk_grams(text)` on a connection (deterministic, innocuous: safe in triggers). False when SQLite
    /// refused it (logged by the caller).
    static func register(on handle: OpaquePointer) -> Bool {
        let flags = SQLITE_UTF8 | SQLITE_DETERMINISTIC | SQLITE_INNOCUOUS
        let rc = sqlite3_create_function_v2(handle, functionName, 1, flags, nil, { context, argc, argv in
            guard argc == 1, let argv, let value = argv[0], sqlite3_value_type(value) != SQLITE_NULL,
                  let raw = sqlite3_value_text(value) else {
                sqlite3_result_null(context)
                return
            }
            let text = String(cString: raw)
            let grams = CJKSearchGrams.grams(text)
            sqlite3_result_text(context, grams, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        }, nil, nil, nil)
        return rc == SQLITE_OK
    }
}
