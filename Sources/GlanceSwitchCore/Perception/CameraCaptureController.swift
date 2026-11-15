import AVFoundation
import Foundation

public protocol CameraCaptureControllerDelegate: AnyObject {
    func cameraCaptureController(_ controller: CameraCaptureController, didCapture sampleBuffer: CMSampleBuffer)
}

/// Owns the AVCaptureSession. Frames are handed to the delegate synchronously on a
/// dedicated serial queue and never touch disk — See's whole contract is "in memory only."
/// Capped at 720p / 15fps: that's plenty of signal for head pose and keeps CPU/battery low
/// for something that's meant to run all day in the background.
public final class CameraCaptureController: NSObject {
    public weak var delegate: CameraCaptureControllerDelegate?

    private let session = AVCaptureSession()
    private let outputQueue = DispatchQueue(label: "glanceswitch.camera.output")
    private var isConfigured = false

    public private(set) var isRunning = false

    public override init() {
        super.init()
    }

    public func requestAccessAndStart(completion: @escaping (Bool) -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            start()
            completion(true)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    if granted { self?.start() }
                    completion(granted)
                }
            }
        default:
            completion(false)
        }
    }

    public func start() {
        outputQueue.async { [weak self] in
            guard let self else { return }
            if !self.isConfigured {
                self.configure()
            }
            if !self.session.isRunning {
                self.session.startRunning()
            }
            DispatchQueue.main.async { self.isRunning = true }
        }
    }

    /// Lifecycle gating: called on lock/sleep notifications and manual pause so the
    /// camera light is only ever on while GlanceSwitch is actively looking.
    public func stop() {
        outputQueue.async { [weak self] in
            guard let self else { return }
            if self.session.isRunning {
                self.session.stopRunning()
            }
            DispatchQueue.main.async { self.isRunning = false }
        }
    }

    private func configure() {
        session.beginConfiguration()
        session.sessionPreset = .hd1280x720

        if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) ?? AVCaptureDevice.default(for: .video),
           let input = try? AVCaptureDeviceInput(device: device),
           session.canAddInput(input) {
            session.addInput(input)

            // Throttle at the device level to <=15fps so Vision never backs up.
            if let range = device.activeFormat.videoSupportedFrameRateRanges.first,
               (try? device.lockForConfiguration()) != nil {
                let targetDuration = CMTime(value: 1, timescale: 15)
                let minDuration = range.minFrameDuration > targetDuration ? range.minFrameDuration : targetDuration
                device.activeVideoMinFrameDuration = minDuration
                device.activeVideoMaxFrameDuration = minDuration
                device.unlockForConfiguration()
            }
        }

        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: outputQueue)
        if session.canAddOutput(output) {
            session.addOutput(output)
        }

        session.commitConfiguration()
        isConfigured = true
    }
}

extension CameraCaptureController: AVCaptureVideoDataOutputSampleBufferDelegate {
    public func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        delegate?.cameraCaptureController(self, didCapture: sampleBuffer)
    }
}
