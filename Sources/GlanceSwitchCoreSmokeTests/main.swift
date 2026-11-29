import CoreGraphics
import Foundation
import GlanceSwitchCore

// Plain-assertion smoke tests for DebounceEngine and PoseToScreenMapper. No XCTest (it isn't
// available under Command Line Tools), and deliberately only `import GlanceSwitchCore` (not
// `@testable`) — these exercise exactly the public surface the GlanceSwitch executable target
// would call, so a passing run also proves that surface is sufficient.
//
// Run with: swift run GlanceSwitchCoreSmokeTests

var failures = 0
var checks = 0

func check(_ name: String, _ condition: @autoclosure () -> Bool) {
    checks += 1
    if !condition() {
        failures += 1
        print("FAIL: \(name)")
    } else {
        print("ok:   \(name)")
    }
}

func checkEqual<T: Equatable>(_ name: String, _ actual: T, _ expected: T) {
    check("\(name) (got \(actual), want \(expected))", actual == expected)
}

let left = Display(id: 1, frame: CGRect(x: 0, y: 0, width: 1920, height: 1080), name: "Left")
let right = Display(id: 2, frame: CGRect(x: 1920, y: 0, width: 1920, height: 1080), name: "Right")
let start = Date(timeIntervalSince1970: 0)

func pose(yaw: Double, confidence: Double = 0.9) -> PoseSample {
    PoseSample(timestamp: 0, yaw: yaw, pitch: 0, roll: 0, confidence: confidence)
}

func makeSettings() -> SettingsStore {
    let defaults = UserDefaults(suiteName: "GlanceSwitchSmokeTests.\(UUID().uuidString)")!
    let settings = SettingsStore(defaults: defaults)
    settings.dwellMs = 300
    settings.typingGuardMs = 2000
    settings.mouseCooldownMs = 1500
    settings.hysteresisDegrees = 4
    settings.deadZoneConfidence = 0.35
    return settings
}

func calibratedMapper() -> PoseToScreenMapper {
    let mapper = PoseToScreenMapper()
    mapper.resetCalibration(with: [
        CalibrationSample(display: left, targetPoint: .zero, pose: pose(yaw: -20)),
        CalibrationSample(display: right, targetPoint: .zero, pose: pose(yaw: 20)),
    ])
    return mapper
}

// MARK: - PoseToScreenMapper

func testPredictsNearestCentroid() {
    let mapper = calibratedMapper()
    checkEqual("predict(-19) -> left", mapper.predict(pose(yaw: -19))?.id, left.id)
    checkEqual("predict(19) -> right", mapper.predict(pose(yaw: 19))?.id, right.id)
}

func testNoCalibrationYieldsNilPrediction() {
    let mapper = PoseToScreenMapper()
    check("predict() is nil before calibration", mapper.predict(pose(yaw: 0)) == nil)
    check("hasCalibration is false before calibration", !mapper.hasCalibration)
}

func testRecordClickRefinesCentroidTowardActualPose() {
    let mapper = calibratedMapper()
    let before = mapper.profiles[left.id]!.centroidYaw
    mapper.recordClick(display: left, pose: pose(yaw: -25))
    let after = mapper.profiles[left.id]!.centroidYaw
    check("click refines centroid toward clicked pose", after < before)
}

func testRecordClickAgainstMispredictedDisplayCountsAsMiss() {
    let mapper = calibratedMapper()
    mapper.recordClick(display: left, pose: pose(yaw: 19))
    checkEqual("miss recorded for left", mapper.profiles[left.id]!.recentMisses, 1)
    checkEqual("prediction recorded for left", mapper.profiles[left.id]!.recentPredictions, 1)
}

func testDegradedDisplaysSurfacesHighMissRate() {
    let mapper = calibratedMapper()
    for _ in 0..<10 {
        mapper.recordClick(display: left, pose: pose(yaw: 19))
    }
    let degraded = mapper.degradedDisplays(threshold: 0.5, minimumSamples: 5)
    check("left flagged as degraded after repeated misses", degraded.contains { $0.id == left.id })
}

// MARK: - CalibrationManager

func testCalibrationWithNoSamplesFailsAndKeepsPreviousCalibration() {
    let mapper = calibratedMapper()
    let manager = CalibrationManager(mapper: mapper, latestPoseProvider: { nil })
    // No displays means no samples, without waiting out the per-display timer.
    manager.start(displays: [])
    checkEqual("calibration without samples fails", manager.state, .failed)
    check("previous calibration is kept", mapper.hasCalibration)
}

// MARK: - DebounceEngine

func testFirstPoseCommitsAfterDwellWithoutHysteresis() {
    let engine = DebounceEngine(settings: makeSettings(), mapper: calibratedMapper())
    checkEqual("first tick is noChange", engine.tick(pose: pose(yaw: -20), now: start), .noChange)
    let decision = engine.tick(pose: pose(yaw: -20), now: start.addingTimeInterval(0.35))
    checkEqual("commits left after dwell", decision, .committed(left))
    checkEqual("currentDisplay is left", engine.currentDisplay?.id, left.id)
}

func testQuickGlanceBelowDwellDoesNotCommit() {
    let engine = DebounceEngine(settings: makeSettings(), mapper: calibratedMapper())
    engine.setCurrentDisplay(left)
    checkEqual("first tick is noChange", engine.tick(pose: pose(yaw: 20), now: start), .noChange)
    let decision = engine.tick(pose: pose(yaw: 20), now: start.addingTimeInterval(0.1))
    checkEqual("100ms glance does not commit", decision, .noChange)
    checkEqual("currentDisplay unchanged", engine.currentDisplay?.id, left.id)
}

func testHysteresisBlocksSwitchNearBoundary() {
    let engine = DebounceEngine(settings: makeSettings(), mapper: calibratedMapper())
    engine.setCurrentDisplay(left)
    let boundaryPose = pose(yaw: 1)
    for i in 0..<5 {
        let decision = engine.tick(pose: boundaryPose, now: start.addingTimeInterval(Double(i) * 0.1))
        checkEqual("boundary tick \(i) is noChange", decision, .noChange)
    }
    checkEqual("currentDisplay still left", engine.currentDisplay?.id, left.id)
}

func testClearTurnPastHysteresisCommitsAfterDwell() {
    let engine = DebounceEngine(settings: makeSettings(), mapper: calibratedMapper())
    engine.setCurrentDisplay(left)
    checkEqual("first tick is noChange", engine.tick(pose: pose(yaw: 20), now: start), .noChange)
    let decision = engine.tick(pose: pose(yaw: 20), now: start.addingTimeInterval(0.35))
    checkEqual("commits right after dwell", decision, .committed(right))
}

func testTypingFreezesSwitchingEvenWithClearTurn() {
    let engine = DebounceEngine(settings: makeSettings(), mapper: calibratedMapper())
    engine.setCurrentDisplay(left)
    engine.markKeystroke(at: start)
    let decision = engine.tick(pose: pose(yaw: 20), now: start.addingTimeInterval(0.5))
    checkEqual("frozen while typing", decision, .frozen(reason: .typing))
    checkEqual("currentDisplay unchanged", engine.currentDisplay?.id, left.id)
}

func testTypingGuardExpiresAfterConfiguredWindow() {
    let engine = DebounceEngine(settings: makeSettings(), mapper: calibratedMapper())
    engine.setCurrentDisplay(left)
    engine.markKeystroke(at: start)
    checkEqual("noChange right after guard expires", engine.tick(pose: pose(yaw: 20), now: start.addingTimeInterval(2.1)), .noChange)
    let decision = engine.tick(pose: pose(yaw: 20), now: start.addingTimeInterval(2.1 + 0.35))
    checkEqual("commits right once guard has expired and dwell elapses", decision, .committed(right))
}

func testMouseActivityFreezesSwitching() {
    let engine = DebounceEngine(settings: makeSettings(), mapper: calibratedMapper())
    engine.setCurrentDisplay(left)
    engine.markMouseActivity(at: start)
    let decision = engine.tick(pose: pose(yaw: 20), now: start.addingTimeInterval(0.5))
    checkEqual("frozen while mouse active", decision, .frozen(reason: .mouseActive))
}

func testLowConfidencePoseIsRejectedAsDeadZone() {
    let engine = DebounceEngine(settings: makeSettings(), mapper: calibratedMapper())
    engine.setCurrentDisplay(left)
    let decision = engine.tick(pose: pose(yaw: 20, confidence: 0.1), now: start)
    checkEqual("rejected as low confidence", decision, .rejected(reason: .lowConfidence))
}

func testPoseFarFromAnyScreenIsRejected() {
    let engine = DebounceEngine(settings: makeSettings(), mapper: calibratedMapper())
    engine.setCurrentDisplay(left)
    let decision = engine.tick(pose: pose(yaw: 90), now: start)
    checkEqual("rejected as far from any screen", decision, .rejected(reason: .farFromAnyScreen))
}

func testNoCalibrationIsRejected() {
    let engine = DebounceEngine(settings: makeSettings(), mapper: PoseToScreenMapper())
    checkEqual("rejected without calibration", engine.tick(pose: pose(yaw: 0), now: start), .rejected(reason: .noCalibration))
}

func testPausedSettingsSuppressesAllDecisions() {
    let settings = makeSettings()
    settings.paused = true
    let engine = DebounceEngine(settings: settings, mapper: calibratedMapper())
    engine.setCurrentDisplay(left)
    checkEqual("noChange while paused (1)", engine.tick(pose: pose(yaw: 20), now: start), .noChange)
    checkEqual("noChange while paused (2)", engine.tick(pose: pose(yaw: 20), now: start.addingTimeInterval(1)), .noChange)
    checkEqual("currentDisplay unchanged while paused", engine.currentDisplay?.id, left.id)
}

testPredictsNearestCentroid()
testNoCalibrationYieldsNilPrediction()
testRecordClickRefinesCentroidTowardActualPose()
testRecordClickAgainstMispredictedDisplayCountsAsMiss()
testDegradedDisplaysSurfacesHighMissRate()
testCalibrationWithNoSamplesFailsAndKeepsPreviousCalibration()
testFirstPoseCommitsAfterDwellWithoutHysteresis()
testQuickGlanceBelowDwellDoesNotCommit()
testHysteresisBlocksSwitchNearBoundary()
testClearTurnPastHysteresisCommitsAfterDwell()
testTypingFreezesSwitchingEvenWithClearTurn()
testTypingGuardExpiresAfterConfiguredWindow()
testMouseActivityFreezesSwitching()
testLowConfidencePoseIsRejectedAsDeadZone()
testPoseFarFromAnyScreenIsRejected()
testNoCalibrationIsRejected()
testPausedSettingsSuppressesAllDecisions()

print("\n\(checks - failures)/\(checks) checks passed")
exit(failures == 0 ? 0 : 1)
