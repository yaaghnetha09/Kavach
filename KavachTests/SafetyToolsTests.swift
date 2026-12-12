import XCTest
import CoreGraphics
@testable import Kavach

@MainActor
final class CheckInAndSOSTests: XCTestCase {
    // MARK: Check in prompt

    func testRaiseCheckIn() {
        let model = AppModel()
        model.page = .profile
        model.raiseCheckIn(.timer(minutes: 15))
        XCTAssertEqual(model.checkIn?.reason, .timer(minutes: 15))
        XCTAssertEqual(model.checkIn?.remaining, CheckInPrompt.window)
        XCTAssertNil(model.page)
    }

    func testSecondCheckInIsIgnored() {
        let model = AppModel()
        model.raiseCheckIn(.timer(minutes: 15))
        model.raiseCheckIn(.offRoute(metres: 400))
        XCTAssertEqual(model.checkIn?.reason, .timer(minutes: 15))
    }

    func testNoCheckInWhileAnSOSIsActive() {
        let model = AppModel()
        model.raiseSOS(.manual)
        model.raiseCheckIn(.timer(minutes: 15))
        XCTAssertNil(model.checkIn)
    }

    func testCheckInCountsDown() {
        let model = AppModel()
        model.raiseCheckIn(.timer(minutes: 15))
        model.run(seconds: 1)
        XCTAssertEqual(model.checkIn?.remaining ?? 0, 29, accuracy: 0.05)
    }

    func testFastForwardCheckIn() {
        let model = AppModel()
        model.fastForwardCheckIn()
        XCTAssertNil(model.checkIn)
        model.raiseCheckIn(.timer(minutes: 15))
        model.fastForwardCheckIn()
        XCTAssertEqual(model.checkIn?.remaining, 3)
        model.run(seconds: 1)
        let remaining = model.checkIn?.remaining
        model.fastForwardCheckIn()
        XCTAssertEqual(model.checkIn?.remaining, remaining)
    }

    func testConfirmSafeWithoutAPrompt() {
        let model = AppModel()
        model.confirmSafe()
        XCTAssertNil(model.checkIn)
        XCTAssertNil(model.toast)
    }

    func testCheckInReasonTexts() {
        let offRoute = CheckInReason.offRoute(metres: 362)
        let dwell = CheckInReason.dwell(seconds: 180)
        let timer = CheckInReason.timer(minutes: 10)
        XCTAssertTrue(offRoute.detail.contains("362 m"))
        XCTAssertTrue(dwell.detail.contains("180 s"))
        XCTAssertTrue(timer.detail.contains("10 minute"))
        XCTAssertEqual(Set([offRoute.title, dwell.title, timer.title]).count, 3)
        XCTAssertEqual(offRoute.trigger, .offRoute)
        XCTAssertEqual(dwell.trigger, .checkInTimeout)
        XCTAssertEqual(timer.trigger, .checkInTimeout)
    }

    // MARK: SOS

    func testRaiseSOS() {
        let model = AppModel()
        model.page = .report
        model.raiseSOS(.manual)
        guard let alert = model.sos else { return XCTFail("no alert") }
        XCTAssertEqual(alert.trigger, .manual)
        XCTAssertFalse(alert.resolved)
        XCTAssertEqual(alert.locationName, "Station Service Road")
        assertClose(alert.location, model.world.serviceRoad[1])
        XCTAssertEqual(alert.contactNames.count, 3)
        XCTAssertEqual(model.sosStage, 0)
        XCTAssertEqual(model.sosDelivered, 0)
        XCTAssertEqual(model.alerts.count, 1)
        XCTAssertEqual(model.alerts[0].id, alert.id)
        XCTAssertNil(model.page)
    }

    func testSecondSOSIsIgnored() {
        let model = AppModel()
        model.raiseSOS(.manual)
        let first = model.sos?.id
        model.raiseSOS(.wakeWord)
        XCTAssertEqual(model.sos?.id, first)
        XCTAssertEqual(model.sos?.trigger, .manual)
        XCTAssertEqual(model.alerts.count, 1)
    }

    func testSOSClosesAnOpenCheckIn() {
        let model = AppModel()
        model.raiseCheckIn(.timer(minutes: 15))
        model.raiseSOS(.manual)
        XCTAssertNil(model.checkIn)
    }

    func testSOSStagesProgress() async {
        let model = AppModel()
        model.raiseSOS(.manual)
        let stored = await model.wait(upTo: 5) { model.sosStage >= 1 }
        XCTAssertTrue(stored)
        let shared = await model.wait(upTo: 10) { model.sosStage == 3 }
        XCTAssertTrue(shared)
        XCTAssertEqual(model.sosDelivered, 3)
    }

    func testSOSWithNoContacts() async {
        let model = AppModel()
        model.contacts = []
        model.raiseSOS(.manual)
        XCTAssertEqual(model.sos?.contactNames, [])
        let shared = await model.wait(upTo: 8) { model.sosStage == 3 }
        XCTAssertTrue(shared)
        XCTAssertEqual(model.sosDelivered, 0)
    }

    func testResolveSOS() {
        let model = AppModel()
        model.resolveSOS()
        XCTAssertTrue(model.alerts.isEmpty)
        model.raiseSOS(.manual)
        model.resolveSOS()
        XCTAssertNil(model.sos)
        XCTAssertEqual(model.sosStage, 0)
        XCTAssertEqual(model.alerts.count, 1)
        XCTAssertTrue(model.alerts[0].resolved)
        XCTAssertNotNil(model.toast)
    }

    func testResolvedSOSStopsUpdating() async {
        let model = AppModel()
        model.raiseSOS(.manual)
        model.resolveSOS()
        await model.pause(1.4)
        XCTAssertEqual(model.sosStage, 0)
        XCTAssertEqual(model.sosDelivered, 0)
    }

    func testNewestAlertComesFirst() {
        let model = AppModel()
        model.raiseSOS(.manual)
        model.resolveSOS()
        model.raiseSOS(.wakeWord)
        XCTAssertEqual(model.alerts.map(\.trigger), [.wakeWord, .manual])
        XCTAssertEqual(model.alerts.map(\.resolved), [false, true])
    }

    func testTriggerNames() {
        XCTAssertEqual(SOSTrigger.wakeWord.rawValue, "Wake Word")
        XCTAssertEqual(SOSTrigger.offRoute.rawValue, "Off Route")
        XCTAssertEqual(SOSTrigger.checkInTimeout.rawValue, "Check In Timeout")
        XCTAssertEqual(SOSTrigger.manual.rawValue, "Manual")
        for trigger in [SOSTrigger.wakeWord, .offRoute, .checkInTimeout, .manual] {
            XCTAssertFalse(trigger.symbol.isEmpty)
        }
    }

    // MARK: Check in timer

    func testTimerStartAndStop() {
        let model = AppModel()
        model.startCheckInTimer()
        XCTAssertEqual(model.checkInTimer, 900)
        model.stopCheckInTimer()
        XCTAssertNil(model.checkInTimer)
        model.checkInMinutes = 10
        model.startCheckInTimer()
        XCTAssertEqual(model.checkInTimer, 600)
    }

    func testTimerRaisesACheckIn() {
        let model = AppModel()
        model.startCheckInTimer()
        let elapsed = model.run(seconds: 30) { model.checkIn != nil }
        XCTAssertEqual(elapsed, 15, accuracy: 0.2)
        XCTAssertEqual(model.checkIn?.reason, .timer(minutes: 15))
        XCTAssertNil(model.checkInTimer)
    }

    func testAnsweringTheTimerCheckInRestartsIt() {
        let model = AppModel()
        model.startCheckInTimer()
        model.run(seconds: 30) { model.checkIn != nil }
        model.confirmSafe()
        XCTAssertNil(model.checkIn)
        XCTAssertEqual(model.checkInTimer, 900)
    }

    func testAMissedTimerCheckInRaisesAnSOS() {
        let model = AppModel()
        model.startCheckInTimer()
        model.run(seconds: 30) { model.checkIn != nil }
        model.run(seconds: 40) { model.sos != nil }
        XCTAssertEqual(model.sos?.trigger, .checkInTimeout)
        XCTAssertNil(model.checkInTimer)
        model.resolveSOS()
        XCTAssertEqual(model.checkInTimer, 900)
    }

    func testTimerWaitsWhileAPromptIsOpen() {
        let model = AppModel()
        model.startCheckInTimer()
        model.raiseCheckIn(.offRoute(metres: 400))
        model.run(seconds: 5)
        XCTAssertEqual(model.checkInTimer, 900)
    }
}

@MainActor
final class FakeCallAndVoiceTests: XCTestCase {
    // MARK: Fake call

    func testTriggerFakeCall() {
        let model = AppModel()
        model.page = .profile
        model.triggerFakeCall(source: "Home")
        XCTAssertEqual(model.fakeCall?.phase, .ringing)
        XCTAssertEqual(model.fakeCall?.caller, "Dad")
        XCTAssertEqual(model.fakeCall?.label, "mobile")
        XCTAssertEqual(model.fakeCall?.source, "Home")
        XCTAssertEqual(model.fakeCall?.seconds, 0)
        XCTAssertNil(model.page)
    }

    func testCallerNameIsUsed() {
        let model = AppModel()
        model.callerName = "Office"
        model.triggerFakeCall(source: "Home")
        XCTAssertEqual(model.fakeCall?.caller, "Office")
    }

    func testSecondCallIsIgnored() {
        let model = AppModel()
        model.triggerFakeCall(source: "Home")
        model.triggerFakeCall(source: "Assistant")
        XCTAssertEqual(model.fakeCall?.source, "Home")
    }

    func testNoFakeCallDuringAnSOS() {
        let model = AppModel()
        model.raiseSOS(.manual)
        model.triggerFakeCall(source: "Home")
        XCTAssertNil(model.fakeCall)
    }

    func testAcceptAndEndCall() {
        let model = AppModel()
        model.acceptCall()
        XCTAssertNil(model.fakeCall)
        model.triggerFakeCall(source: "Home")
        model.run(seconds: 2)
        XCTAssertEqual(model.fakeCall?.seconds ?? 0, 2, accuracy: 0.05)
        model.acceptCall()
        XCTAssertEqual(model.fakeCall?.phase, .active)
        XCTAssertEqual(model.fakeCall?.seconds, 0)
        model.run(seconds: 3)
        XCTAssertEqual(model.fakeCall?.seconds ?? 0, 3, accuracy: 0.05)
        model.acceptCall()
        XCTAssertEqual(model.fakeCall?.seconds ?? 0, 3, accuracy: 0.05)
        model.endCall()
        XCTAssertNil(model.fakeCall)
    }

    func testAnUnansweredCallEnds() {
        let model = AppModel()
        model.triggerFakeCall(source: "Home")
        model.run(seconds: 39)
        XCTAssertNotNil(model.fakeCall)
        model.run(seconds: 2)
        XCTAssertNil(model.fakeCall)
    }

    func testAnAnsweredCallKeepsGoing() {
        let model = AppModel()
        model.triggerFakeCall(source: "Home")
        model.acceptCall()
        model.run(seconds: 45)
        XCTAssertEqual(model.fakeCall?.phase, .active)
    }

    // MARK: Shake detector

    func testAShakeStartsAFakeCall() {
        let model = AppModel()
        model.run(seconds: 1)
        model.simulateShake()
        let elapsed = model.run(seconds: 3) { model.fakeCall != nil }
        XCTAssertLessThan(elapsed, 1.2)
        XCTAssertEqual(model.fakeCall?.phase, .ringing)
        XCTAssertEqual(model.fakeCall?.source, "Shake gesture")
        XCTAssertGreaterThan(model.accel.max() ?? 0, 2.4)
        XCTAssertEqual(model.accel.count, 150)
        XCTAssertEqual(model.shakePeaks, 3)
    }

    func testShakeSourceIsRecorded() {
        let model = AppModel()
        model.simulateShake(source: "Device shake")
        model.run(seconds: 3) { model.fakeCall != nil }
        XCTAssertEqual(model.fakeCall?.source, "Device shake")
    }

    func testPeakCounterResets() {
        let model = AppModel()
        model.simulateShake()
        model.run(seconds: 3) { model.fakeCall != nil }
        model.endCall()
        model.run(seconds: 3)
        XCTAssertEqual(model.shakePeaks, 0)
        XCTAssertNil(model.fakeCall)
    }

    func testShakeCanBeSwitchedOff() {
        let model = AppModel()
        model.shakeEnabled = false
        model.simulateShake()
        model.run(seconds: 3)
        XCTAssertNil(model.fakeCall)
        XCTAssertLessThan(model.accel.max() ?? 9, 2.4)
    }

    func testHandMovementNoiseNeverTriggers() {
        let model = AppModel()
        model.run(seconds: 30)
        XCTAssertNil(model.fakeCall)
        XCTAssertEqual(model.shakePeaks, 0)
        for sample in model.accel {
            XCTAssertGreaterThan(sample, 0.9)
            XCTAssertLessThan(sample, 1.1)
        }
    }

    func testShakeDuringACallIsIgnored() {
        let model = AppModel()
        model.triggerFakeCall(source: "Home")
        model.simulateShake()
        model.endCall()
        model.run(seconds: 3)
        XCTAssertNil(model.fakeCall)
    }

    // MARK: Voice guard

    func testVoiceGuardSwitch() {
        let model = AppModel()
        model.setVoiceGuard(false)
        XCTAssertFalse(model.voiceGuardOn)
        XCTAssertEqual(model.voicePhase, .idle)
        model.setVoiceGuard(true)
        XCTAssertTrue(model.voiceGuardOn)
        XCTAssertEqual(model.voicePhase, .listening)
        XCTAssertEqual(model.heardText, "")
    }

    func testWakePhraseIsIgnoredWhenTheGuardIsOff() async {
        let model = AppModel()
        model.setVoiceGuard(false)
        model.simulateWakePhrase()
        XCTAssertEqual(model.voicePhase, .idle)
        await model.pause(0.3)
        XCTAssertNil(model.sos)
        XCTAssertEqual(model.heardText, "")
    }

    func testWakePhraseRaisesAnSOS() async {
        let model = AppModel()
        model.simulateWakePhrase()
        XCTAssertEqual(model.voicePhase, .heard)
        model.simulateWakePhrase()
        let heard = await model.wait(upTo: 5) { model.heardText == "Code Red Kavach" }
        XCTAssertTrue(heard)
        XCTAssertNil(model.sos)
        let raised = await model.wait(upTo: 6) { model.sos != nil }
        XCTAssertTrue(raised)
        XCTAssertEqual(model.sos?.trigger, .wakeWord)
        XCTAssertEqual(model.voicePhase, .listening)
        XCTAssertEqual(model.heardText, "")
        XCTAssertEqual(model.alerts.count, 1)
    }
}
