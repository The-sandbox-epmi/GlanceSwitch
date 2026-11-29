import Foundation

/// The "smart, not twitchy" layer. Takes a raw (display, distance) prediction from Match
/// on every pose sample and decides whether it actually warrants a focus switch, applying:
///
///   - dead-zone rejection (low confidence / pose far from every screen)
///   - mouse priority (frozen while mouse/trackpad active, + cooldown)
///   - typing guard (frozen while typing, + cooldown after last keystroke)
///   - dwell threshold (candidate must hold for N ms before it commits)
///   - hysteresis at boundaries (leaving the current display requires a clearer margin
///     than just "nearest" — stops edge ping-pong)
///
/// This is a pure state machine driven by `tick(pose:now:)`; everything else (camera,
/// AX calls) is injected or owned by the caller so this can be unit tested without a camera.
public final class DebounceEngine {
    public enum Decision: Equatable {
        case noChange
        case frozen(reason: FreezeReason)
        case rejected(reason: RejectReason)
        case committed(Display)
    }

    public enum FreezeReason: Equatable { case mouseActive, typing }
    public enum RejectReason: Equatable { case lowConfidence, noCalibration, farFromAnyScreen }

    private let settings: SettingsStore
    private let mapper: PoseToScreenMapper

    public private(set) var currentDisplay: Display?
    private var candidateDisplay: Display?
    private var candidateSince: Date?

    private var lastKeystrokeAt: Date?
    private var lastMouseActivityAt: Date?

    /// Nearest-display distance beyond which a pose is considered "not looking at any
    /// screen" (desk, phone, ceiling) rather than a noisy read on the actual nearest one.
    private let farFromAnyScreenDegrees: Double = 28

    public init(settings: SettingsStore, mapper: PoseToScreenMapper) {
        self.settings = settings
        self.mapper = mapper
    }

    public func markKeystroke(at date: Date = Date()) {
        lastKeystrokeAt = date
    }

    public func markMouseActivity(at date: Date = Date()) {
        lastMouseActivityAt = date
    }

    public func setCurrentDisplay(_ display: Display?) {
        currentDisplay = display
        resetCandidate()
    }

    public func tick(pose: PoseSample, now: Date = Date()) -> Decision {
        guard !settings.paused else { return .noChange }
        guard mapper.hasCalibration else { return .rejected(reason: .noCalibration) }
        guard pose.confidence >= settings.deadZoneConfidence else {
            resetCandidate()
            return .rejected(reason: .lowConfidence)
        }

        guard let (nearest, nearestDistance) = mapper.nearest(to: pose) else {
            return .rejected(reason: .noCalibration)
        }
        guard nearestDistance <= farFromAnyScreenDegrees else {
            resetCandidate()
            return .rejected(reason: .farFromAnyScreen)
        }

        if let mouseAt = lastMouseActivityAt,
           now.timeIntervalSince(mouseAt) * 1000 < settings.mouseCooldownMs {
            return .frozen(reason: .mouseActive)
        }
        if let keyAt = lastKeystrokeAt,
           now.timeIntervalSince(keyAt) * 1000 < settings.typingGuardMs {
            return .frozen(reason: .typing)
        }

        guard let current = currentDisplay else {
            // No current display yet (first run) — commit immediately once dwell is satisfied,
            // there's nothing to apply hysteresis against.
            return evaluateDwell(candidate: nearest, now: now)
        }

        if nearest.id == current.id {
            resetCandidate()
            return .noChange
        }

        // Hysteresis: the new display must beat the current one by more than the configured
        // margin, not just be nearest — otherwise a pose sitting right on the boundary would
        // flicker focus back and forth every frame.
        let currentDistance = mapper.distance(from: pose, to: current)
        guard currentDistance - nearestDistance > settings.hysteresisDegrees else {
            resetCandidate()
            return .noChange
        }

        return evaluateDwell(candidate: nearest, now: now)
    }

    private func evaluateDwell(candidate: Display, now: Date) -> Decision {
        if candidateDisplay?.id != candidate.id {
            candidateDisplay = candidate
            candidateSince = now
            return .noChange
        }
        guard let since = candidateSince else {
            candidateSince = now
            return .noChange
        }
        guard now.timeIntervalSince(since) * 1000 >= settings.dwellMs else {
            return .noChange
        }
        currentDisplay = candidate
        resetCandidate()
        return .committed(candidate)
    }

    private func resetCandidate() {
        candidateDisplay = nil
        candidateSince = nil
    }
}
