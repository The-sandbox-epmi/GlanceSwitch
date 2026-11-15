import AppKit
import Combine
import Foundation
import GlanceSwitchCore

/// Wires See -> Match -> Type together and owns the lifecycle gating (camera stops on
/// lock/sleep, manual pause) and the online-learning click hook. This is the one object
/// AppDelegate/MenuBarExtra talk to; everything else here is unaware of SwiftUI.
final class GlanceSwitchEngine: ObservableObject {
    @Published private(set) var latestPose: PoseSample?
    @Published private(set) var isAccessibilityTrusted = false
    @Published private(set) var isCameraAuthorized = false
    @Published private(set) var degradedDisplays: [Display] = []
    @Published private(set) var hasCalibration = false
    @Published private(set) var hasEverFocusedSuccessfully = false

    let settings = SettingsStore.shared
    let mapper = PoseToScreenMapper()
    lazy var calibration = CalibrationManager(mapper: mapper, latestPoseProvider: { [weak self] in self?.latestPose })
    private lazy var calibrationOverlay = CalibrationOverlayController()

    private let camera = CameraCaptureController()
    private let poseEstimator = PoseEstimator()
    private lazy var debounce = DebounceEngine(settings: settings, mapper: mapper)
    private let registry = WindowRegistry()
    private lazy var focusManager = FocusManager(registry: registry, settings: settings)
    private let activityMonitor = ActivityMonitor()

    private var clickObserver: Any?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var pauseHotkeyMonitor: Any?
    private var driftCheckTimer: Timer?
    private var calibrationStateCancellable: AnyCancellable?

    func start() {
        poseEstimator.delegate = self
        camera.delegate = poseEstimator

        isAccessibilityTrusted = AccessibilityBridge.isTrusted
        if !isAccessibilityTrusted {
            AccessibilityBridge.requestTrust()
        }

        camera.requestAccessAndStart { [weak self] granted in
            self?.isCameraAuthorized = granted
        }

        activityMonitor.onKeyActivity = { [weak self] in self?.debounce.markKeystroke() }
        activityMonitor.onMouseActivity = { [weak self] in self?.debounce.markMouseActivity() }
        activityMonitor.start()

        clickObserver = ActivityMonitor.addClickLocationObserver { [weak self] point in
            self?.handleClick(at: point)
        }

        registry.startObserving(displays: { Display.current() })

        registerLifecycleGating()
        registerPauseHotkey()
        calibrationOverlay.bind(to: calibration)
        calibrationStateCancellable = calibration.$state.sink { [weak self] state in
            if case .finished = state { self?.hasCalibration = true }
        }

        driftCheckTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            self?.refreshDriftStatus()
        }
    }

    func stop() {
        camera.stop()
        activityMonitor.stop()
        registry.stopObserving()
        if let clickObserver { NSEvent.removeMonitor(clickObserver) }
        if let pauseHotkeyMonitor { NSEvent.removeMonitor(pauseHotkeyMonitor) }
        workspaceObservers.forEach { NotificationCenter.default.removeObserver($0) }
        driftCheckTimer?.invalidate()
    }

    func togglePause() {
        settings.paused.toggle()
        if settings.paused {
            camera.stop()
        } else if isCameraAuthorized {
            camera.start()
        }
    }

    func runCalibration() {
        calibration.start(displays: Display.current())
    }

    // MARK: - Pipeline

    private func handlePose(_ pose: PoseSample) {
        latestPose = pose

        // First committed pose seeds `currentDisplay` without going through hysteresis.
        if debounce.currentDisplay == nil, let nearest = mapper.predict(pose) {
            debounce.setCurrentDisplay(nearest)
        }

        switch debounce.tick(pose: pose) {
        case .committed(let display):
            if focusManager.focus(display) {
                hasEverFocusedSuccessfully = true
            }
        case .noChange, .frozen, .rejected:
            break
        }
    }

    private func handleClick(at cocoaPoint: CGPoint) {
        // ActivityMonitor reports NSEvent.mouseLocation, which is Cocoa space; Display.frame
        // is Quartz space (see ScreenCoordinates) — convert before testing containment.
        let point = ScreenCoordinates.quartzPoint(fromCocoa: cocoaPoint)
        guard settings.onlineLearningEnabled,
              let pose = latestPose,
              let display = Display.display(containing: point, in: Display.current()) else {
            return
        }
        mapper.recordClick(display: display, pose: pose)
    }

    private func refreshDriftStatus() {
        degradedDisplays = mapper.degradedDisplays()
    }

    // MARK: - Lifecycle gating

    private func registerLifecycleGating() {
        let center = DistributedNotificationCenter.default()
        let lockObserver = center.addObserver(
            forName: Notification.Name("com.apple.screenIsLocked"),
            object: nil, queue: .main
        ) { [weak self] _ in self?.camera.stop() }
        let unlockObserver = center.addObserver(
            forName: Notification.Name("com.apple.screenIsUnlocked"),
            object: nil, queue: .main
        ) { [weak self] _ in
            guard let self, !self.settings.paused, self.isCameraAuthorized else { return }
            self.camera.start()
        }

        let sleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.camera.stop() }
        let wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self, !self.settings.paused, self.isCameraAuthorized else { return }
            self.camera.start()
        }

        workspaceObservers = [lockObserver, unlockObserver, sleepObserver, wakeObserver]
    }

    private func registerPauseHotkey() {
        // Matches by typed character (via charactersIgnoringModifiers) rather than a
        // hardcoded physical keyCode, so ⇧⌘G works regardless of keyboard layout. A
        // shipping build should still move to the Carbon RegisterEventHotKey API (or let
        // the user rebind) for a dedicated-hotkey registration instead of a passive monitor.
        pauseHotkeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard event.modifierFlags.isSuperset(of: [.shift, .command]),
                  event.charactersIgnoringModifiers?.lowercased() == "g" else { return }
            self?.togglePause()
        }
    }
}

extension GlanceSwitchEngine: PoseEstimatorDelegate {
    func poseEstimator(_ estimator: PoseEstimator, didProduce sample: PoseSample) {
        DispatchQueue.main.async { [weak self] in
            self?.handlePose(sample)
        }
    }
}
