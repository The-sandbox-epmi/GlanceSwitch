import CoreGraphics
import Foundation

/// Raw head/eye pose signal for a single camera frame, entirely on-device.
/// Angles are in degrees: yaw > 0 is turned right, pitch > 0 is looking up.
public struct PoseSample {
    public let timestamp: TimeInterval
    public let yaw: Double
    public let pitch: Double
    public let roll: Double
    /// Confidence of the underlying face observation (0...1). Low-confidence
    /// samples (profile views, poor lighting) are dropped before they reach Match.
    public let confidence: Double

    public init(timestamp: TimeInterval, yaw: Double, pitch: Double, roll: Double, confidence: Double) {
        self.timestamp = timestamp
        self.yaw = yaw
        self.pitch = pitch
        self.roll = roll
        self.confidence = confidence
    }
}

/// One calibration point: "while you looked at (targetX, targetY) on `display`,
/// your head pose was (yaw, pitch)." The dot-following calibration flow in
/// CalibrationManager collects a cluster of these per display, plus extra
/// samples along shared screen edges to sharpen boundary hysteresis.
public struct CalibrationSample {
    public let display: Display
    public let targetPoint: CGPoint
    public let pose: PoseSample

    public init(display: Display, targetPoint: CGPoint, pose: PoseSample) {
        self.display = display
        self.targetPoint = targetPoint
        self.pose = pose
    }
}
