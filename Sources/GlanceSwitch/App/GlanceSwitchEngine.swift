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
    @Published private(set) var calibrationFailed = false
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
    /// Each observer is stored with its center, because it can only be removed from that one.
    private var lifecycleObservers: [(center: NotificationCenter, token: NSObjectProtocol)] = []
    private var pauseHotkeyMonitor: Any?
    private var driftCheckTimer: Timer?
    private var accessibilityCheckTimer: Timer?
    private var calibrationStateCancellable: AnyCancellable?

    func start() {
        poseEstimator.delegate = self
        camera.delegate = poseEstimator

        isAccessibilityTrusted = AccessibilityBridge.isTrusted
        if !isAccessibilityTrusted {
            AccessibilityBridge.requestTrust()
        }

        camera.requestAccess { [weak self] granted in
            self?.isCameraAuthorized = granted
            self?.resumeCameraIfAllowed()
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
            guard let self else { return }
            self.calibrationFailed = state == .failed
            self.hasCalibration = self.mapper.hasCalibration
        }

        driftCheckTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            self?.refreshDriftStatus()
        }
        // macOS has no public notification for Accessibility changes, so poll.
        accessibilityCheckTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.refreshAccessibilityStatus()
        }
    }

    func stop() {
        camera.stop()
        activityMonitor.stop()
        registry.stopObserving()
        if let clickObserver { NSEvent.removeMonitor(clickObserver) }
        if let pauseHotkeyMonitor { NSEvent.removeMonitor(pauseHotkeyMonitor) }
        lifecycleObservers.forEach { $0.center.removeObserver($0.token) }
        lifecycleObservers.removeAll()
        driftCheckTimer?.invalidate()
        accessibilityCheckTimer?.invalidate()
    }

    func togglePause() {
        settings.paused.toggle()
        if settings.paused {
            camera.stop()
        } else {
            resumeCameraIfAllowed()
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

    private func refreshAccessibilityStatus() {
        let trusted = AccessibilityBridge.isTrusted
        guard trusted != isAccessibilityTrusted else { return }
        isAccessibilityTrusted = trusted

        // Global key monitors added before access was granted may not receive key events,
        // which would leave the typing guard and pause hotkey dead. Re-add them.
        if trusted {
            activityMonitor.stop()
            activityMonitor.start()
            registerPauseHotkey()
        }
    }

    // MARK: - Lifecycle gating

    private func registerLifecycleGating() {
        let lockCenter = DistributedNotificationCenter.default()
        let lockObserver = lockCenter.addObserver(
            forName: Notification.Name("com.apple.screenIsLocked"),
            object: nil, queue: .main
        ) { [weak self] _ in self?.camera.stop() }
        let unlockObserver = lockCenter.addObserver(
            forName: Notification.Name("com.apple.screenIsUnlocked"),
            object: nil, queue: .main
        ) { [weak self] _ in self?.resumeCameraIfAllowed() }

        let workspaceCenter = NSWorkspace.shared.notificationCenter
        let sleepObserver = workspaceCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.camera.stop() }
        let wakeObserver = workspaceCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.resumeCameraIfAllowed() }

        lifecycleObservers = [
            (lockCenter, lockObserver),
            (lockCenter, unlockObserver),
            (workspaceCenter, sleepObserver),
            (workspaceCenter, wakeObserver),
        ]
    }

    private func resumeCameraIfAllowed() {
        guard !settings.paused, isCameraAuthorized else { return }
        camera.start()
    }

    private func registerPauseHotkey() {
        if let pauseHotkeyMonitor { NSEvent.removeMonitor(pauseHotkeyMonitor) }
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
