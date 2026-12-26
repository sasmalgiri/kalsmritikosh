//
//  ProcessActivityETATests.swift
//  KalsmritikoshTests
//
//  Investigator's run 2026-12-16: Auto-fill (four steps of very unequal length) showed "~35:59 left" from its first step
//  and finished in about 90 seconds. A coarse job shows no time estimate until two of its units are done; fine-grained
//  work (hundreds of files) still estimates from 2 % on.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Process activity — honest time estimates")
struct ProcessActivityETATests {

    @Test("A coarse job estimates nothing from its first unit, and does from its second; fine work estimates from 2 %")
    func coarseAndFine() {
        let start = Date(timeIntervalSince1970: 1_000)
        let later = start.addingTimeInterval(60)
        var coarse = ProcessActivity(title: "Auto-filling the case…", startedAt: start, unitsDone: 1, unitsTotal: 4)
        #expect(coarse.statusLine(now: later) == "1/4", "no '~… left' from one of four steps")
        #expect(coarse.etaSeconds(now: later) == nil)
        coarse.unitsDone = 2
        #expect(coarse.etaSeconds(now: later) == 60, "half done after a minute: about a minute left")
        #expect(coarse.statusLine(now: later) == "2/4 · ~1:00 left")

        let fine = ProcessActivity(title: "Reading your files…", startedAt: start, unitsDone: 5, unitsTotal: 200)
        #expect(fine.etaSeconds(now: later) != nil, "2.5 % of 200 files: the rate is a fair signal")
        let tooEarly = ProcessActivity(title: "Reading your files…", startedAt: start, unitsDone: 2, unitsTotal: 200)
        #expect(tooEarly.etaSeconds(now: later) == nil, "1 % is not")
        let indeterminate = ProcessActivity(title: "Thinking…", startedAt: start)
        #expect(indeterminate.etaSeconds(now: later) == nil)
        #expect(indeterminate.statusLine(now: later) == "running 1:00")
    }
}
