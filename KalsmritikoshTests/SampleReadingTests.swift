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
}
