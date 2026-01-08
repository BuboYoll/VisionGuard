//
//  EyeTrackingService.swift
//  VisionGuard
//
//  护眼卫士 - macOS护眼应用
//  基于BlinkMore的眼睛追踪服务
//

import Foundation
import Combine
import AVFoundation
import Vision
import AppKit

class EyeTrackingService: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    @Published var isEyeOpen: Bool = false
    @Published var isActive: Bool = false
    @Published var availableCameras: [(id: String, name: String)] = []
    @Published var eyesNotDetected: Bool = false  // 是否持续无法检测到眼睛
    @Published var lastDetectionFailureReason: String = ""  // 最后一次检测失败的原因

    // Cached preference values
    private var cachedEARSensitivity: Double = Constants.defaultEARSensitivity
    private var cancellables = Set<AnyCancellable>()

    // Eye detection failure tracking
    private var consecutiveFailureCount: Int = 0
    private let failureThreshold: Int = 30  // 约2-3秒无法检测到眼睛（每秒处理约15帧）

    // Camera capture components
    private var captureSession: AVCaptureSession?
    private var videoDataOutput: AVCaptureVideoDataOutput?
    private let captureSessionQueue = DispatchQueue(label: "com.visionguard.capturesession", qos: .userInitiated)
    private let videoDataOutputQueue = DispatchQueue(label: "com.visionguard.videodata", qos: .userInitiated)

    // Vision request
    private let faceLandmarksRequest = VNDetectFaceLandmarksRequest()

    // Frame skipping for performance
    private var frameCounter = 0
    private let frameProcessingInterval = 2 // Process every 2nd frame

    // Eye Aspect Ratio (EAR) threshold
    private var earThreshold: Double {
        return cachedEARSensitivity
    }

    // State tracking properties to prevent race conditions
    private var isCleaningUp = false
    private var isStoppingTracking = false
    private var trackingStopTime: Date?

    // Reference to preferences service
    private let preferencesService = PreferencesService.shared

    override init() {
        super.init()
        faceLandmarksRequest.constellation = .constellation76Points

        // Initialize cached values
        updateCachedPreferences()

        // Discover available cameras
        discoverAvailableCameras()

        // 监听摄像头连接/断开事件
        setupCameraObservers()
    }

    /// 设置摄像头连接/断开监听
    private func setupCameraObservers() {
        // 监听设备连接
        NotificationCenter.default.addObserver(
            forName: AVCaptureDevice.wasConnectedNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self = self else { return }
            if let device = notification.object as? AVCaptureDevice {
                print("Camera connected: \(device.localizedName)")
            }
            // 延迟重新发现摄像头，给设备初始化的时间
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                self?.discoverAvailableCameras()
            }
        }

        // 监听设备断开
        NotificationCenter.default.addObserver(
            forName: AVCaptureDevice.wasDisconnectedNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self = self else { return }
            if let device = notification.object as? AVCaptureDevice {
                print("Camera disconnected: \(device.localizedName)")
            }
            // 立即更新摄像头列表
            self.discoverAvailableCameras()
        }
    }

    deinit {
        print("EyeTrackingService being deinitialized")

        // 移除摄像头连接/断开监听
        NotificationCenter.default.removeObserver(self, name: AVCaptureDevice.wasConnectedNotification, object: nil)
        NotificationCenter.default.removeObserver(self, name: AVCaptureDevice.wasDisconnectedNotification, object: nil)

        cancellables.removeAll()

        if Thread.isMainThread {
            if !isCleaningUp {
                isCleaningUp = true
                self.cleanupResources()
            }
        } else {
            isCleaningUp = true
            DispatchQueue.main.async {
                self.cleanupResources()
            }
        }

        print("EyeTrackingService deinit complete")
    }

    private func cleanupResources() {
        let startTime = Date()
        print("Starting camera resource cleanup")

        if let session = captureSession, session.isRunning {
            captureSessionQueue.sync {
                session.stopRunning()
            }
            print("Stopped running capture session")
        }

        videoDataOutput?.setSampleBufferDelegate(nil, queue: nil)

        if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
           (try? device.lockForConfiguration()) != nil {
            device.unlockForConfiguration()
            print("Unlocked camera device configuration")
        }

        videoDataOutput = nil
        captureSession = nil

        print("Camera resources cleaned up - took \(Date().timeIntervalSince(startTime)) seconds")
    }

    // MARK: - Setup and Configuration

    func startTracking() {
        if isStoppingTracking {
            print("Cannot start tracking while stop is in progress - try again later")
            return
        }

        updateCachedPreferences()
        setupPreferenceListeners()

        captureSessionQueue.async { [weak self] in
            guard let self = self else { return }

            if self.captureSession == nil {
                self.setupCameraCapture()
            }

            if let session = self.captureSession, !session.isRunning {
                session.startRunning()

                DispatchQueue.main.async {
                    self.isActive = true
                }

                print("Eye tracking started")
            }
        }
    }

    func stopTracking() {
        if isStoppingTracking {
            print("Stop tracking already in progress, ignoring duplicate call")
            return
        }

        isStoppingTracking = true
        trackingStopTime = Date()

        cancellables.removeAll()

        captureSessionQueue.async { [weak self] in
            guard let self = self else { return }

            if let session = self.captureSession, session.isRunning {
                session.stopRunning()

                Thread.sleep(forTimeInterval: 0.1)

                DispatchQueue.main.async {
                    self.isActive = false
                    self.isEyeOpen = false
                    self.isStoppingTracking = false
                    if let stopTime = self.trackingStopTime {
                        print("Eye tracking stopped - took \(Date().timeIntervalSince(stopTime)) seconds")
                    } else {
                        print("Eye tracking stopped")
                    }
                }
            } else {
                DispatchQueue.main.async {
                    self.isStoppingTracking = false
                }
            }
        }
    }

    func prepareForTermination() {
        print("Preparing eye tracking for termination")

        if !isCleaningUp {
            isCleaningUp = true

            cancellables.removeAll()

            captureSessionQueue.sync {
                if let session = self.captureSession, session.isRunning {
                    session.stopRunning()
                    Thread.sleep(forTimeInterval: 0.1)
                }

                self.videoDataOutput?.setSampleBufferDelegate(nil, queue: nil)
                self.videoDataOutput = nil
                self.captureSession = nil
            }

            print("Eye tracking termination preparation complete")
        }
    }

    private func setupCameraCapture() {
        let session = AVCaptureSession()
        session.sessionPreset = .medium

        guard let device = getSelectedCameraDevice() else {
            print("Failed to access selected camera")
            return
        }

        do {
            let input = try AVCaptureDeviceInput(device: device)
            if session.canAddInput(input) {
                session.addInput(input)
            } else {
                print("Failed to add camera input")
                return
            }
        } catch {
            print("Failed to create camera input: \(error.localizedDescription)")
            return
        }

        let videoOutput = AVCaptureVideoDataOutput()
        videoOutput.setSampleBufferDelegate(self, queue: videoDataOutputQueue)
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]

        if session.canAddOutput(videoOutput) {
            session.addOutput(videoOutput)

            if let connection = videoOutput.connection(with: .video) {
                if #available(macOS 14.0, *) {
                    connection.videoRotationAngle = 0
                } else {
                    connection.videoOrientation = .portrait
                }
                connection.isEnabled = true
            }

            self.videoDataOutput = videoOutput
        } else {
            print("Failed to add video output")
            return
        }

        self.captureSession = session
    }

    // MARK: - AVCaptureVideoDataOutputSampleBufferDelegate

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        frameCounter += 1
        if frameCounter % frameProcessingInterval != 0 {
            return
        }

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            return
        }

        let imageRequestHandler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up, options: [:])

        do {
            try imageRequestHandler.perform([faceLandmarksRequest])
            processVisionResults(faceLandmarksRequest)
        } catch {
            print("Failed to perform Vision request: \(error.localizedDescription)")
        }
    }

    // MARK: - Vision Results Processing

    private func processVisionResults(_ request: VNRequest) {
        guard let observations = request.results as? [VNFaceObservation],
              let faceObservation = observations.first else {
            pauseEyeTracking(reason: "No face detected")
            return
        }

        if observations.count > 1 {
            pauseEyeTracking(reason: "Multiple faces detected")
            return
        }

        guard let landmarks = faceObservation.landmarks else {
            pauseEyeTracking(reason: "No face landmarks detected")
            return
        }

        guard let leftEyeLandmarks = landmarks.leftEye, let rightEyeLandmarks = landmarks.rightEye else {
            pauseEyeTracking(reason: "Eyes not detected")
            return
        }

        let leftEyePoints = leftEyeLandmarks.normalizedPoints
        let rightEyePoints = rightEyeLandmarks.normalizedPoints

        let leftEAR = calculateEAR(points: leftEyePoints)
        let rightEAR = calculateEAR(points: rightEyePoints)

        let avgEAR = (leftEAR + rightEAR) / 2.0

        let eyesOpen = avgEAR > earThreshold

        if frameCounter % 30 == 0 {
            print("Left EAR: \(leftEAR), Right EAR: \(rightEAR), Average EAR: \(avgEAR), Eyes Open: \(eyesOpen)")
        }

        updateEyeState(eyesOpen)
    }

    // MARK: - Eye Aspect Ratio (EAR) calculation

    private func calculateEAR(points: [CGPoint]) -> Double {
        guard points.count >= 6 else {
            print("Insufficient eye landmarks for EAR calculation")
            return 0.0
        }

        let h1 = distanceBetween(points[1], points[5])
        let h2 = distanceBetween(points[2], points[4])

        let w = distanceBetween(points[0], points[3])

        guard w > 0 else { return 0.0 }

        let ear = (h1 + h2) / (2.0 * w)
        return ear
    }

    private func distanceBetween(_ point1: CGPoint, _ point2: CGPoint) -> Double {
        let xDiff = point2.x - point1.x
        let yDiff = point2.y - point1.y
        return sqrt(xDiff * xDiff + yDiff * yDiff)
    }

    private func updateEyeState(_ currentEyeState: Bool) {
        // 成功检测到眼睛，重置失败计数
        resetDetectionFailure()

        DispatchQueue.main.async { [weak self] in
            if self?.isEyeOpen != currentEyeState {
                self?.isEyeOpen = currentEyeState
                print("Eye state changed to: \(currentEyeState ? "OPEN" : "CLOSED")")
            }
        }
    }

    private func pauseEyeTracking(reason: String) {
        consecutiveFailureCount += 1

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            if self.isEyeOpen {
                print("Pausing eye tracking: \(reason)")
                self.isEyeOpen = false
            }

            self.lastDetectionFailureReason = reason

            // 如果连续失败次数超过阈值，设置 eyesNotDetected 标志
            if self.consecutiveFailureCount >= self.failureThreshold && !self.eyesNotDetected {
                self.eyesNotDetected = true
                print("Eyes not detected for extended period: \(reason)")
            }
        }
    }

    private func resetDetectionFailure() {
        if consecutiveFailureCount > 0 {
            consecutiveFailureCount = 0
            DispatchQueue.main.async { [weak self] in
                if self?.eyesNotDetected == true {
                    self?.eyesNotDetected = false
                    self?.lastDetectionFailureReason = ""
                    print("Eyes detection restored")
                }
            }
        }
    }

    private func updateCachedPreferences() {
        cachedEARSensitivity = preferencesService.earSensitivity

        let sensitivityLabel: String
        let range = Constants.maxEARSensitivity - Constants.minEARSensitivity
        let step = range / 2.0
        let relative = cachedEARSensitivity - Constants.minEARSensitivity

        if relative < step * 0.5 {
            sensitivityLabel = "high"
        } else if relative < step * 1.5 {
            sensitivityLabel = "medium"
        } else {
            sensitivityLabel = "low"
        }

        print("Cached EAR sensitivity updated to: \(cachedEARSensitivity) (\(sensitivityLabel) sensitivity)")
    }

    private func setupPreferenceListeners() {
        cancellables.removeAll()

        preferencesService.$earSensitivity
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newValue in
                guard let self = self else { return }
                self.cachedEARSensitivity = newValue
                print("Updated cached EAR sensitivity to: \(newValue)")
            }
            .store(in: &cancellables)
    }

    // MARK: - Camera Discovery and Selection

    func discoverAvailableCameras() {
        let discoverySession = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .external],
            mediaType: .video,
            position: .unspecified
        )

        let cameras = discoverySession.devices.map { device in
            (id: device.uniqueID, name: device.localizedName)
        }

        DispatchQueue.main.async {
            self.availableCameras = cameras
            print("Discovered \(cameras.count) camera(s): \(cameras.map { $0.name }.joined(separator: ", "))")
        }
    }

    private func getSelectedCameraDevice() -> AVCaptureDevice? {
        if let selectedID = preferencesService.selectedCameraID {
            if let device = AVCaptureDevice(uniqueID: selectedID) {
                print("Using selected camera: \(device.localizedName)")
                return device
            } else {
                print("Selected camera not found, falling back to default")
            }
        }

        let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
        if let device = device {
            print("Using default front camera: \(device.localizedName)")
            DispatchQueue.main.async {
                self.preferencesService.selectedCameraID = device.uniqueID
            }
        }
        return device
    }

    func switchCamera(to cameraID: String) {
        guard let newDevice = AVCaptureDevice(uniqueID: cameraID) else {
            print("Failed to find camera with ID: \(cameraID)")
            return
        }

        print("Switching to camera: \(newDevice.localizedName)")

        preferencesService.selectedCameraID = cameraID

        if isActive {
            captureSessionQueue.async { [weak self] in
                guard let self = self else { return }

                if let session = self.captureSession, session.isRunning {
                    session.stopRunning()
                }

                if let session = self.captureSession {
                    for input in session.inputs {
                        session.removeInput(input)
                    }
                }

                do {
                    let input = try AVCaptureDeviceInput(device: newDevice)
                    if let session = self.captureSession, session.canAddInput(input) {
                        session.addInput(input)
                        session.startRunning()
                        print("Successfully switched camera")
                    } else {
                        print("Failed to add new camera input")
                    }
                } catch {
                    print("Failed to create input for new camera: \(error.localizedDescription)")
                }
            }
        }
    }
}
