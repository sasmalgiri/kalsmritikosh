//
//  TranscriptionOnThisMacTests.swift
//  KalsmritikoshTests
//
//  LS33 (owner 2026-12-07) — recordings are transcribed on this Mac with Apple's on-device speech recognition; online
//  transcription is not offered, even if the relay reports its transcription service set up, and no in-app text promises
//  that a recording goes to Google or is paid for with AI credits.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("LS33 — recordings are transcribed on this Mac; online transcription is not offered")
struct TranscriptionOnThisMacTests {
    @Test("Online transcription stays off even when the relay says its transcription service is set up")
    func notOfferedEvenIfRelaySaysSo() {
        #expect(AIIncludedRelay.onlineTranscriptionReleased == false)
        AIIncludedRelay.noteTranscription(["transcription": true])
        #expect(AIIncludedRelay.transcriptionOffered == false)
        AIIncludedRelay.noteTranscription(["transcription": false])
        #expect(AIIncludedRelay.transcriptionOffered == false)
    }

    @Test("The in-app texts that describe AI plans and sends say recordings stay on this Mac and never name Google or Gemini")
    func textsAreTrue() {
        let texts = [
            LegalNotice.privacyStatement,
            AISetupText.destination(.included),
            OnlineProviderKind.included.documentTerms,
            OnlineProviderKind.included.documentAttestation,
        ] + SubscriptionPlan.allCases.filter { $0.tier.limits != nil }.map { PlanOffer.aiTerms($0) }
        for text in texts {
            #expect(!text.contains("Google") && !text.contains("Gemini"), Comment(rawValue: text))
        }
        #expect(LegalNotice.privacyStatement.contains("Recordings are transcribed on this Mac"))
        #expect(OnlineToolDocuments.transcriptionNotOffered.contains("transcribed on this Mac by Apple's on-device speech recognition"))
        #expect(LegalNotice.termsVersion.hasPrefix("1.16"))
    }
}
