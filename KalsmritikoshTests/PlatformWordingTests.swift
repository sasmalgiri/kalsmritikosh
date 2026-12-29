//
//  PlatformWordingTests.swift
//  KalsmritikoshTests
//
//  iPhone and iPad say "this device", "Files" and "Touch and hold" where the Mac says "this Mac", "Finder" and
//  "Right-click" (2026-12-29). The runtime rules and the catalogue's DEVICE_RULES are one list.
//

import Testing
import Foundation
@testable import Kalsmritikosh

struct PlatformWordingTests {
    private static let repoRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    @Test("The runtime rules are the catalogue's DEVICE_RULES, in the same order")
    func rulesMatchTheCatalogueScript() throws {
        let py = try String(contentsOf: Self.repoRoot.appendingPathComponent("scripts/l10n/l10n.py"), encoding: .utf8)
        let block = try #require(py.range(of: "DEVICE_RULES = [").map { py[$0.upperBound...] })
        let body = try #require(block.range(of: "\n]").map { block[..<$0.lowerBound] })
        let pairs = try NSRegularExpression(pattern: #"\(r"\\b(.+?)\\b", "(.+?)"\)"#)
            .matches(in: String(body), range: NSRange(body.startIndex..., in: body))
            .map { m -> (String, String) in
                let s = String(body)
                return (String(s[Range(m.range(at: 1), in: s)!]), String(s[Range(m.range(at: 2), in: s)!]))
            }
        let swift = PlatformWording.rules.map { (String($0.pattern.dropFirst(2).dropLast(2)), $0.replacement) }
        #expect(pairs.count == swift.count)
        #expect(pairs.map(\.0) == swift.map(\.0))
        #expect(pairs.map(\.1) == swift.map(\.1))
    }

    @Test("A longer phrase is replaced before a shorter one inside it")
    func specificBeforeGeneral() {
        let names = PlatformWording.rules.map(\.pattern)
        let touchID = names.firstIndex(of: #"\bTouch ID or your Mac password\b"#)
        let yourMac = names.firstIndex(of: #"\byour Mac\b"#)
        #expect(touchID != nil && yourMac != nil && touchID! < yourMac!)
        #expect(names.firstIndex(of: #"\bthe Finder\b"#)! < names.firstIndex(of: #"\bFinder\b"#)!)
    }

    @MainActor @Test("The device's words on iPhone and iPad; the Mac's text unchanged")
    func wordsPerDevice() {
        let text = "Unlock with Touch ID or your Mac password. Right-click a row, or open it in the Finder (⌘O)."
        #if os(macOS)
        #expect(PlatformWording.device(text) == text)
        #else
        let out = PlatformWording.device(text)
        #expect(out.contains("Face ID, Touch ID or the device passcode"))
        #expect(out.contains("Touch and hold a row"))
        #expect(out.contains("the Files app"))
        #expect(!out.contains("Mac"))
        if PlatformDevice.isPhone { #expect(!out.contains("⌘")) } else { #expect(out.contains("(⌘O)")) }
        #endif
    }
}
