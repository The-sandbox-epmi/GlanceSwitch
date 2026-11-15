import Vision
import AVFoundation
import Foundation

public protocol PoseEstimatorDelegate: AnyObject {
    func poseEstimator(_ estimator: PoseEstimator, didProduce sample: PoseSample)
}

/// Runs VNDetectFaceRectanglesRequest (revision 3, which populates roll/yaw/pitch)
/// on each camera frame entirely on-device. This is the whole of "See": no landmarks,
/// no image ever leaves this object, nothing is written to disk.
public final class PoseEstimator: CameraCaptureControllerDelegate {
    public weak var delegate: PoseEstimatorDelegate?

    private let sequenceHandler = VNSequenceRequestHandler()

    public init() {}

    public func cameraCaptureController(_ controller: CameraCaptureController, didCapture sampleBuffer: CMSampleBuffer) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        let request = VNDetectFaceRectanglesRequest()
        request.revision = VNDetectFaceRectanglesRequestRevision3

        let orientation = CGImagePropertyOrientation.up
        do {
            try sequenceHandler.perform([request], on: pixelBuffer, orientation: orientation)
        } catch {
            return
        }

        guard let face = request.results?.first,
              let yaw = face.yaw?.doubleValue,
              let pitch = face.pitch?.doubleValue else {
            return
        }
        let roll = face.roll?.doubleValue ?? 0

        // Vision reports radians; the rest of the pipeline (and the debug HUD) works in degrees.
        let sample = PoseSample(
            timestamp: CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds,
            yaw: yaw * 180 / .pi,
            pitch: pitch * 180 / .pi,
            roll: roll * 180 / .pi,
            confidence: Double(face.confidence)
        )

        delegate?.poseEstimator(self, didProduce: sample)
    }
}
