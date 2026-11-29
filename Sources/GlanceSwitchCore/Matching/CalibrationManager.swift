import AppKit
import Combine
import Foundation

/// Drives the "follow a dot around each screen, ~20s each" calibration flow: for each
/// display, a dot visits interior points plus extra points along edges shared with
/// neighboring displays (those edge samples are what let PoseToScreenMapper's hysteresis
/// be accurate right where ping-pong would otherwise happen).
public final class CalibrationManager: ObservableObject {
    public enum State: Equatable {
        case idle
        case running(display: Display, targetPoint: CGPoint, pointIndex: Int, totalPoints: Int)
        case finished
        /// No face was seen during the whole run; any previous calibration is kept.
        case failed
    }

    @Published public private(set) var state: State = .idle

    private let mapper: PoseToScreenMapper
    private let latestPoseProvider: () -> PoseSample?
    private let perDisplayDuration: TimeInterval = 20
    private var collected: [CalibrationSample] = []
    private var samplingTimer: Timer?

    public init(mapper: PoseToScreenMapper, latestPoseProvider: @escaping () -> PoseSample?) {
        self.mapper = mapper
        self.latestPoseProvider = latestPoseProvider
    }

    public func start(displays: [Display]) {
        collected.removeAll()
        runCalibration(for: displays, displayIndex: 0)
    }

    private func runCalibration(for displays: [Display], displayIndex: Int) {
        guard displayIndex < displays.count else {
            guard !collected.isEmpty else {
                state = .failed
                return
            }
            mapper.resetCalibration(with: collected)
            state = .finished
            return
        }
        let display = displays[displayIndex]
        let points = calibrationPoints(for: display, allDisplays: displays)
        collectPoints(points, display: display, index: 0) { [weak self] in
            self?.runCalibration(for: displays, displayIndex: displayIndex + 1)
        }
    }

    private func collectPoints(_ points: [CGPoint], display: Display, index: Int, onDone: @escaping () -> Void) {
        guard index < points.count else {
            onDone()
            return
        }
        state = .running(display: display, targetPoint: points[index], pointIndex: index, totalPoints: points.count)

        let dwellPerPoint = perDisplayDuration / Double(points.count)
        let sampleInterval: TimeInterval = 0.15
        var elapsed: TimeInterval = 0

        samplingTimer?.invalidate()
        samplingTimer = Timer.scheduledTimer(withTimeInterval: sampleInterval, repeats: true) { [weak self] timer in
            guard let self else { return }
            if let pose = self.latestPoseProvider(), pose.confidence > 0.5 {
                self.collected.append(CalibrationSample(display: display, targetPoint: points[index], pose: pose))
            }
            elapsed += sampleInterval
            if elapsed >= dwellPerPoint {
                timer.invalidate()
                self.collectPoints(points, display: display, index: index + 1, onDone: onDone)
            }
        }
    }

    /// Interior grid plus edge midpoints shared with adjacent displays.
    private func calibrationPoints(for display: Display, allDisplays: [Display]) -> [CGPoint] {
        let f = display.frame
        var points: [CGPoint] = [
            CGPoint(x: f.midX, y: f.midY),
            CGPoint(x: f.minX + f.width * 0.15, y: f.minY + f.height * 0.15),
            CGPoint(x: f.maxX - f.width * 0.15, y: f.minY + f.height * 0.15),
            CGPoint(x: f.minX + f.width * 0.15, y: f.maxY - f.height * 0.15),
            CGPoint(x: f.maxX - f.width * 0.15, y: f.maxY - f.height * 0.15),
        ]

        for other in allDisplays where other.id != display.id {
            if abs(other.frame.minX - f.maxX) < 1 || abs(other.frame.maxX - f.minX) < 1 {
                // Shared vertical edge.
                let sharedY = max(f.minY, other.frame.minY) ... min(f.maxY, other.frame.maxY)
                if !sharedY.isEmpty {
                    let x = abs(other.frame.minX - f.maxX) < 1 ? f.maxX - 4 : f.minX + 4
                    points.append(CGPoint(x: x, y: (sharedY.lowerBound + sharedY.upperBound) / 2))
                }
            } else if abs(other.frame.minY - f.maxY) < 1 || abs(other.frame.maxY - f.minY) < 1 {
                // Shared horizontal edge.
                let sharedX = max(f.minX, other.frame.minX) ... min(f.maxX, other.frame.maxX)
                if !sharedX.isEmpty {
                    let y = abs(other.frame.minY - f.maxY) < 1 ? f.maxY - 4 : f.minY + 4
                    points.append(CGPoint(x: (sharedX.lowerBound + sharedX.upperBound) / 2, y: y))
                }
            }
        }

        return points
    }

    public func cancel() {
        samplingTimer?.invalidate()
        samplingTimer = nil
        state = .idle
    }
}
