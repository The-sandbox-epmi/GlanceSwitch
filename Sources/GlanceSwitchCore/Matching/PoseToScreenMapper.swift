import CoreGraphics
import Foundation

/// A learned (yaw, pitch) centroid for one display, plus enough bookkeeping to detect
/// drift ("Focus often misses on DELL U2720Q... Recalibrate").
public struct DisplayProfile {
    public let display: Display
    public var centroidYaw: Double
    public var centroidPitch: Double
    public var sampleCount: Int
    public var recentMisses: Int = 0
    public var recentPredictions: Int = 0

    public var missRate: Double {
        recentPredictions == 0 ? 0 : Double(recentMisses) / Double(recentPredictions)
    }
}

/// Match: the regression from head pose to physical display.
///
/// This is intentionally a simple, inspectable model rather than an opaque ML blob —
/// one centroid per display in (yaw, pitch) space, nearest-centroid classification,
/// and an exponential moving average update rule for online learning. It's exactly
/// expressive enough for "which of N displays am I facing," which is all Match needs;
/// a heavier model would just make the recalibration/drift-detection story harder to reason about.
public final class PoseToScreenMapper {
    public private(set) var profiles: [CGDirectDisplayID: DisplayProfile] = [:]

    /// Online-learning smoothing factor: higher = adapts faster to sitting closer/farther,
    /// lower = more resistant to a single mis-click.
    private let learningRate: Double = 0.08
    private let missWindowSize = 40

    public init() {}

    public func resetCalibration(with samples: [CalibrationSample]) {
        profiles.removeAll()
        let grouped = Dictionary(grouping: samples, by: { $0.display.id })
        for (id, group) in grouped {
            let display = group[0].display
            let meanYaw = group.map(\.pose.yaw).reduce(0, +) / Double(group.count)
            let meanPitch = group.map(\.pose.pitch).reduce(0, +) / Double(group.count)
            profiles[id] = DisplayProfile(
                display: display,
                centroidYaw: meanYaw,
                centroidPitch: meanPitch,
                sampleCount: group.count
            )
        }
    }

    /// Nearest-centroid prediction. Returns nil if there's no calibration yet.
    public func predict(_ pose: PoseSample) -> Display? {
        bestCandidate(for: pose)?.display
    }

    /// Distance (degrees) from `pose` to the nearest centroid, and to the current display's
    /// centroid — DebounceEngine uses the gap between these for hysteresis at boundaries.
    /// Precondition: `hasCalibration` is true.
    public func distances(for pose: PoseSample) -> (nearest: Display, nearestDistance: Double, toCurrent: (Display) -> Double) {
        let best = bestCandidate(for: pose)!
        return (best.display, best.distance, { [weak self] display in
            guard let profile = self?.profiles[display.id] else { return .infinity }
            return Self.distance(pose, profile)
        })
    }

    public var hasCalibration: Bool { !profiles.isEmpty }

    /// "You look where you click": every click on the display you were facing nudges
    /// that display's centroid toward the pose you had at click time, and flags a miss
    /// against whichever display the model *would* have predicted if it disagreed.
    public func recordClick(display: Display, pose: PoseSample) {
        guard var clickedProfile = profiles[display.id] else { return }

        if let predicted = bestCandidate(for: pose), predicted.display.id != display.id {
            clickedProfile.recentMisses += 1
        }
        clickedProfile.recentPredictions += 1
        if clickedProfile.recentPredictions > missWindowSize {
            // Keep the miss-rate window rolling rather than averaging over all-time history.
            clickedProfile.recentMisses = Int(Double(clickedProfile.recentMisses) * 0.5)
            clickedProfile.recentPredictions = Int(Double(clickedProfile.recentPredictions) * 0.5)
        }

        clickedProfile.centroidYaw += learningRate * (pose.yaw - clickedProfile.centroidYaw)
        clickedProfile.centroidPitch += learningRate * (pose.pitch - clickedProfile.centroidPitch)
        clickedProfile.sampleCount += 1
        profiles[display.id] = clickedProfile
    }

    /// Displays whose recent miss rate suggests the mapping has drifted and a recalibration
    /// prompt is warranted.
    public func degradedDisplays(threshold: Double = 0.35, minimumSamples: Int = 10) -> [Display] {
        profiles.values
            .filter { $0.recentPredictions >= minimumSamples && $0.missRate >= threshold }
            .map(\.display)
    }

    private struct Candidate {
        let display: Display
        let distance: Double
    }

    private func bestCandidate(for pose: PoseSample) -> Candidate? {
        profiles.values
            .map { Candidate(display: $0.display, distance: Self.distance(pose, $0)) }
            .min { $0.distance < $1.distance }
    }

    private static func distance(_ pose: PoseSample, _ profile: DisplayProfile) -> Double {
        let dy = pose.yaw - profile.centroidYaw
        let dp = pose.pitch - profile.centroidPitch
        return (dy * dy + dp * dp).squareRoot()
    }
}
