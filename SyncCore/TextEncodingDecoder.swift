//
//  TextEncodingDecoder.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Format coverage D9 (2026-12-21): text files in a legacy encoding were decoded as lossy UTF-8 and reported "Read" — a
//  Shift_JIS register came out as "�����ԍ�", a Windows-1252 CSV lost every umlaut and €, and a UTF-16 note's evidence
//  blocks were garbage so none of its words could be found. This is the ONE decoder every plain-text reader uses (the
//  Mac's TextLoader, SpreadsheetLoader CSV and the plain-text / CSV / structured-text structural parsers; the phone
//  reader may use it too), so the knowledge object, the evidence blocks and the chunks all see the same text.
//
//  Order, most certain first:
//    1. a byte-order mark (UTF-8, UTF-16 LE/BE) — certain;
//    2. strict UTF-8 (any ASCII file too) — certain; but UTF-16 without a mark whose text is ASCII-range is ALSO valid
//       UTF-8 (NUL is a legal UTF-8 byte), so the NUL-pattern check of step 3 runs first and wins when it matches;
//    3. UTF-16 without a mark, recognised by its NUL pattern (ASCII-range text has a zero in every other byte) — guessed;
//    4. Apple's detector limited to Shift_JIS, GB 18030 (a superset of GBK), EUC-KR, Windows-1252 and ISO Latin-1, with
//       no lossy conversion — guessed. Skipped when the bytes contain a NUL: no text in those encodings does, and
//       Latin-1 would otherwise "decode" any binary file (a video, a picture) into control-character noise;
//    5. lossy UTF-8 — the last resort, never silent: `isLossy` is set.
//  A guessed or lossy decode is reported (`isGuessed`) so the reader can mark the extraction partial: the words are
//  readable and searchable, but the encoding was inferred, not declared.
//

import Foundation

nonisolated enum TextEncodingDecoder {

    nonisolated struct Decoded: Sendable, Equatable {
        /// The decoded text (a leading byte-order mark is removed).
        let text: String
        /// A stable lower-case name: "utf-8", "utf-8-bom", "utf-16-le", "utf-16-be", "shift_jis", "gb18030", "euc-kr",
        /// "windows-1252", "iso-8859-1" or "utf-8-lossy".
        let encoding: String
        /// True when the encoding was inferred (no byte-order mark, not valid UTF-8).
        let isGuessed: Bool
        /// True when undecodable bytes were replaced (U+FFFD) — the last resort.
        let isLossy: Bool
    }

    /// The legacy encodings the detector may choose, with their stable names. Order is the detector's preference.
    nonisolated static let legacyCandidates: [(encoding: String.Encoding, name: String)] = [
        (.shiftJIS, "shift_jis"),
        (cfEncoding(CFStringEncodings.GB_18030_2000), "gb18030"),
        (cfEncoding(CFStringEncodings.EUC_KR), "euc-kr"),
        (.windowsCP1252, "windows-1252"),
        (.isoLatin1, "iso-8859-1")
    ]

    nonisolated static func decode(_ data: Data) -> Decoded {
        let bytes = [UInt8](data.prefix(4))
        // 1. Byte-order marks.
        if bytes.count >= 3, bytes[0] == 0xEF, bytes[1] == 0xBB, bytes[2] == 0xBF,
           let s = String(data: data.dropFirst(3), encoding: .utf8) {
            return Decoded(text: s, encoding: "utf-8-bom", isGuessed: false, isLossy: false)
        }
        if bytes.count >= 2, bytes[0] == 0xFF, bytes[1] == 0xFE,
           let s = String(data: data.dropFirst(2), encoding: .utf16LittleEndian) {
            return Decoded(text: stripBOM(s), encoding: "utf-16-le", isGuessed: false, isLossy: false)
        }
        if bytes.count >= 2, bytes[0] == 0xFE, bytes[1] == 0xFF,
           let s = String(data: data.dropFirst(2), encoding: .utf16BigEndian) {
            return Decoded(text: stripBOM(s), encoding: "utf-16-be", isGuessed: false, isLossy: false)
        }
        // 3 before 2. UTF-16 without a mark, by the NUL pattern (ASCII-range UTF-16 is valid UTF-8 too).
        if let (encoding, name) = utf16ByNULPattern(data), let s = String(data: data, encoding: encoding) {
            return Decoded(text: s, encoding: name, isGuessed: true, isLossy: false)
        }
        // 2. Strict UTF-8.
        if let s = String(data: data, encoding: .utf8) {
            return Decoded(text: s, encoding: "utf-8", isGuessed: false, isLossy: false)
        }
        // 4. Apple's detector, limited to the legacy encodings above, never lossy; never for bytes with a NUL.
        guard !data.contains(0) else {
            return Decoded(text: String(decoding: data, as: UTF8.self), encoding: "utf-8-lossy", isGuessed: true, isLossy: true)
        }
        var converted: NSString?
        var lossy: ObjCBool = false
        let detected = NSString.stringEncoding(
            for: data,
            encodingOptions: [
                .suggestedEncodingsKey: legacyCandidates.map { NSNumber(value: $0.encoding.rawValue) },
                .useOnlySuggestedEncodingsKey: true,
                .allowLossyKey: false
            ],
            convertedString: &converted,
            usedLossyConversion: &lossy)
        if detected != 0, !lossy.boolValue, let s = converted as String?,
           let name = legacyCandidates.first(where: { $0.encoding.rawValue == detected })?.name {
            return Decoded(text: s, encoding: name, isGuessed: true, isLossy: false)
        }
        // 5. Last resort: lossy UTF-8 (U+FFFD for undecodable bytes) — reported, never silent.
        return Decoded(text: String(decoding: data, as: UTF8.self), encoding: "utf-8-lossy", isGuessed: true, isLossy: true)
    }

    /// UTF-16 without a byte-order mark: in the first 4 KB, at least a quarter of the code units carry a zero in one
    /// byte position and almost none in the other. Returns nil for anything else (an odd length is not UTF-16).
    nonisolated static func utf16ByNULPattern(_ data: Data) -> (String.Encoding, String)? {
        let sample = [UInt8](data.prefix(4096))
        guard sample.count >= 4, sample.count % 2 == 0, data.count % 2 == 0 else { return nil }
        var evenZeros = 0, oddZeros = 0
        for i in stride(from: 0, to: sample.count, by: 2) {
            if sample[i] == 0 { evenZeros += 1 }
            if sample[i + 1] == 0 { oddZeros += 1 }
        }
        let units = sample.count / 2
        let many = max(1, units / 4), few = max(1, units / 50)
        if oddZeros >= many, evenZeros <= few { return (.utf16LittleEndian, "utf-16-le") }
        if evenZeros >= many, oddZeros <= few { return (.utf16BigEndian, "utf-16-be") }
        return nil
    }

    private nonisolated static func stripBOM(_ s: String) -> String {
        s.hasPrefix("\u{FEFF}") ? String(s.dropFirst()) : s
    }

    private nonisolated static func cfEncoding(_ e: CFStringEncodings) -> String.Encoding {
        String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(e.rawValue)))
    }
}
