import AVFoundation
import Foundation
import Observation
import os
import Vision

/// Real-time opt-in front-camera eye-contact status (no video or images are ever saved).
enum GazeStatus: Sendable, Equatable {
    case off
    case unavailable
    case permissionDenied
    case searching
    case aligned
    case drifting

    var isEnabled: Bool {
        switch self {
        case .searching, .aligned, .drifting:
            return true
        case .off, .unavailable, .permissionDenied:
            return false
        }
    }

    var isAligned: Bool {
        self == .aligned
    }

    var statusLabel: String {
        switch self {
        case .off:
            return "Eye Contact Off"
        case .unavailable:
            return "Camera Unavailable"
        case .permissionDenied:
            return "Camera Denied"
        case .searching:
            return "Finding Face"
        case .aligned:
            return "Lens Contact"
        case .drifting:
            return "Look at Lens"
        }
    }
}

/// Optional front-camera eye-contact monitor throttled to ~2.5–3 fps on a serial queue.
@MainActor
@Observable
final class GazeMonitorService {
    private(set) var status: GazeStatus = .off

    var isEnabled: Bool { status.isEnabled }
    var statusLabel: String { status.statusLabel }
    var isAligned: Bool { status.isAligned }

    private let sessionController = GazeCaptureController()

    func toggle() async {
        if isEnabled || status == .searching {
            stop()
        } else {
            await start()
        }
    }

    func start() async {
        guard !isEnabled else { return }

        let authStatus = AVCaptureDevice.authorizationStatus(for: .video)
        switch authStatus {
        case .authorized:
            break
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            guard granted else {
                status = .permissionDenied
                return
            }
        case .denied, .restricted:
            status = .permissionDenied
            return
        @unknown default:
            status = .unavailable
            return
        }

        status = .searching
        let started = await sessionController.start { [weak self] newStatus in
            Task { @MainActor [weak self] in
                guard let self, self.status != .off else { return }
                self.status = newStatus
            }
        }

        if !started {
            status = .unavailable
        }
    }

    func stop() {
        status = .off
        sessionController.stop()
    }
}

// MARK: - Serial Camera & Vision Controller

private final class GazeCaptureController: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.speechcoach.vision.gaze", qos: .utility)
    private var captureSession: AVCaptureSession?
    private var delegate: CameraGazeDelegate?

    func start(onStatus: @escaping @Sendable (GazeStatus) -> Void) async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async { [weak self] in
                guard let self else {
                    continuation.resume(returning: false)
                    return
                }

                self.tearDownSessionOnQueue()

                guard let device = Self.frontCameraDevice() else {
                    continuation.resume(returning: false)
                    return
                }

                do {
                    let input = try AVCaptureDeviceInput(device: device)
                    let session = AVCaptureSession()
                    session.beginConfiguration()
                    if session.canSetSessionPreset(.vga640x480) {
                        session.sessionPreset = .vga640x480
                    }

                    guard session.canAddInput(input) else {
                        session.commitConfiguration()
                        continuation.resume(returning: false)
                        return
                    }
                    session.addInput(input)

                    let output = AVCaptureVideoDataOutput()
                    output.alwaysDiscardsLateVideoFrames = true
                    output.videoSettings = [
                        kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA)
                    ]

                    let gazeDelegate = CameraGazeDelegate(onStatus: onStatus)
                    output.setSampleBufferDelegate(gazeDelegate, queue: self.queue)

                    guard session.canAddOutput(output) else {
                        session.commitConfiguration()
                        continuation.resume(returning: false)
                        return
                    }
                    session.addOutput(output)
                    session.commitConfiguration()

                    self.delegate = gazeDelegate
                    self.captureSession = session
                    session.startRunning()
                    continuation.resume(returning: true)
                } catch {
                    continuation.resume(returning: false)
                }
            }
        }
    }

    func stop() {
        queue.async { [weak self] in
            self?.tearDownSessionOnQueue()
        }
    }

    private func tearDownSessionOnQueue() {
        if let session = captureSession {
            if session.isRunning {
                session.stopRunning()
            }
            captureSession = nil
        }
        delegate = nil
    }

    private static func frontCameraDevice() -> AVCaptureDevice? {
        if let trueDepth = AVCaptureDevice.default(.builtInTrueDepthCamera, for: .video, position: .front) {
            return trueDepth
        }
        return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
    }
}

// MARK: - Throttled Vision Delegate

private final class CameraGazeDelegate: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let lastAnalysisTime = OSAllocatedUnfairLock<TimeInterval>(initialState: 0)
    private let onStatus: @Sendable (GazeStatus) -> Void
    private let minInterval: TimeInterval = 0.35

    init(onStatus: @escaping @Sendable (GazeStatus) -> Void) {
        self.onStatus = onStatus
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        let now = ProcessInfo.processInfo.systemUptime
        let shouldProcess = lastAnalysisTime.withLock { lastTime -> Bool in
            guard now - lastTime >= minInterval else { return false }
            lastTime = now
            return true
        }
        guard shouldProcess, let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            return
        }

        // Release pixel buffers immediately during 2–3 minute drills.
        autoreleasepool {
            let request = VNDetectFaceLandmarksRequest()
            let handler = VNImageRequestHandler(
                cvPixelBuffer: pixelBuffer,
                orientation: .leftMirrored,
                options: [:]
            )

            do {
                try handler.perform([request])
                guard let observations = request.results,
                      let primaryFace = observations.max(by: {
                          ($0.boundingBox.width * $0.boundingBox.height) < ($1.boundingBox.width * $1.boundingBox.height)
                      }) else {
                    onStatus(.searching)
                    return
                }

                let yaw = abs(primaryFace.yaw?.doubleValue ?? 0)
                let pitch = abs(primaryFace.pitch?.doubleValue ?? 0)
                let isAligned = yaw <= 0.28 && pitch <= 0.28
                onStatus(isAligned ? .aligned : .drifting)
            } catch {
                onStatus(.searching)
            }
        }
    }
}
