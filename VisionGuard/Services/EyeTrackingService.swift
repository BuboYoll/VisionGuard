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

/// 单帧人脸几何信息（供姿势检测使用），坐标为 Vision 归一化坐标（原点左下）
struct FaceMetrics {
    /// 人脸包围盒高度（0-1），作为"到摄像头距离"的代理：脸越近越大
    let boundingBoxHeight: Double
    /// 人脸包围盒中心 Y（0-1）
    let boundingBoxCenterY: Double
    /// 人脸包围盒中心 X（0-1），侧置摄像头模式检测水平前伸位移用
    let boundingBoxCenterX: Double
    /// 鼻部关键点相对人脸框中线的水平偏移（人脸框宽度比例，-0.5~0.5）。
    /// 侧脸时鼻子投影偏向面部朝向一侧，因此该值的符号即"用户前方"
    /// 在画面中的方向——与 Vision yaw 的符号约定和镜像无关
    let noseOffsetX: Double?
    /// 双眼中心间距（图像归一化坐标欧氏距离），首选的"到摄像头距离"代理。
    /// 俯仰旋转轴与双眼连线平行 → 抬头/低头投影长度不变；
    /// 欧氏距离 → 歪头（roll）不变；左右转头只会使其缩小（安全方向）。
    /// 相比人脸框高度，对头部旋转鲁棒得多。
    let eyeDistance: Double?
    /// Vision 估计的头部俯仰角（弧度），部分设备/版本可能为 nil。诊断用
    let pitch: Double?
    let timestamp: Date
}

class EyeTrackingService: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    @Published var isEyeOpen: Bool = false
    @Published var isActive: Bool = false
    @Published var availableCameras: [(id: String, name: String)] = []
    @Published var eyesNotDetected: Bool = false  // 是否持续无法检测到眼睛
    @Published var lastDetectionFailureReason: String = ""  // 最后一次检测失败的原因
    /// 最近一次成功检测到人脸的几何信息；nil 表示当前检测不到人脸。
    /// 约 1Hz 发布（姿势变化慢，无需更高频率），供 PostureDetectionService 订阅。
    @Published var latestFaceMetrics: FaceMetrics? = nil

    // Cached preference values
    private var cachedEARSensitivity: Double = Constants.defaultEARSensitivity
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Blink Statistics Tracking
    /// 眨眼次数统计（用于计算每分钟眨眼频率）
    private var blinkCount: Int = 0
    /// 上一次眼睛状态，用于检测眨眼（睁眼->闭眼->睁眼）
    private var previousEyeStateForBlink: Bool? = nil
    /// 是否处于闭眼状态（用于检测完整的眨眼周期）
    private var isInBlinkCycle: Bool = false
    /// 有效追踪时间开始点
    private var validTrackingStartTime: Date? = nil
    /// 累计有效追踪时间（秒）
    private var totalValidTrackingTime: TimeInterval = 0
    /// 当前是否处于有效追踪状态
    private var isValidlyTracking: Bool = false

    // Eye detection failure tracking
    private var consecutiveFailureCount: Int = 0
    private let failureThreshold: Int = 30  // 约2-3秒无法检测到眼睛（每秒处理约15帧）

    // Camera capture components
    private var captureSession: AVCaptureSession?
    private var videoDataOutput: AVCaptureVideoDataOutput?
    // .utility 让视频处理尽量跑在能效核上，5fps 的眨眼检测对延迟不敏感
    private let captureSessionQueue = DispatchQueue(label: "com.visionguard.capturesession", qos: .utility)
    private let videoDataOutputQueue = DispatchQueue(label: "com.visionguard.videodata", qos: .utility)

    // Vision request
    private let faceLandmarksRequest = VNDetectFaceLandmarksRequest()

    // Frame skipping for performance.
    // 摄像头本身已经被锁到 ~10fps（见 setupCameraCapture），这里再隔帧处理一次，
    // 实际 Vision 调用频率约 5fps —— 对眨眼检测足够（典型眨眼持续 ~250ms）。
    private var frameCounter = 0
    private let frameProcessingInterval = 2
    // 人不在屏幕前（eyesNotDetected）时降到 ~1fps，避免空转烧 CPU/ANE。
    // 用户回来后第一帧检测到人脸即恢复 5fps，恢复延迟 ≤1 秒。
    private let idleFrameProcessingInterval = 10
    // 当前生效的处理间隔：主线程写、视频队列读，Int 撕裂读风险可忽略
    private var currentProcessingInterval = 2

    // Capture frame rate (fps) cap to reduce CPU/GPU/Neural Engine usage.
    // BlinkMore 默认让摄像头按 30fps 输出，丢弃多余帧只在 CPU 侧节流；
    // 这里直接限制摄像头硬件帧率，减少 ISP/编解码与 Vision 工作量。
    private let captureFrameRate: Int32 = 10

    // Track whether processing was paused due to display sleep.
    private var pausedForDisplaySleep = false

    // Block-based notification observer tokens (need explicit removal).
    private var notificationObservers: [NSObjectProtocol] = []

    // Capture session 相关的观察者（挂在 NotificationCenter.default 上，随 session 生命周期管理）
    private var sessionObservers: [NSObjectProtocol] = []

    // MARK: - Session Health Watchdog
    // 系统深睡/摄像头被占用等情况下，AVCaptureSession 可能被系统悄悄停掉且
    // 不触发任何我们已监听的通知。看门狗定期检查最近一次收到视频帧的时间，
    // 超时则重启会话——这是"离开电脑回来后眨眼提醒失效"问题的最终兜底。
    private var watchdogTimer: Timer?
    private let watchdogInterval: TimeInterval = 30
    private let frameStaleThreshold: TimeInterval = 20
    private let frameTimeLock = NSLock()
    private var lastFrameTime = Date()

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

        // 监听显示器睡眠/唤醒事件，关屏时暂停摄像头节能
        setupDisplaySleepObservers()
    }

    /// 监听显示器睡眠 / 系统唤醒，节省关屏期间的能耗
    private func setupDisplaySleepObservers() {
        let workspaceNC = NSWorkspace.shared.notificationCenter

        let sleepToken = workspaceNC.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.pauseForDisplaySleep()
        }
        notificationObservers.append(sleepToken)

        let wakeToken = workspaceNC.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.resumeAfterDisplayWake()
        }
        notificationObservers.append(wakeToken)

        // 系统深度睡眠唤醒（可能不伴随 screensDidWake 的可靠时序，且此时
        // 摄像头会话往往已被系统停掉）。延迟 2 秒等摄像头硬件就绪后再恢复。
        let systemWakeToken = workspaceNC.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                self?.resumeAfterDisplayWake()
            }
        }
        notificationObservers.append(systemWakeToken)
    }

    private func pauseForDisplaySleep() {
        // 不要求 session.isRunning：系统深睡时会话可能已被系统先停掉，
        // 只要功能启用就记录暂停状态，保证唤醒路径一定会尝试恢复。
        guard isActive else { return }
        pausedForDisplaySleep = true
        captureSessionQueue.async { [weak self] in
            guard let self = self, let session = self.captureSession, session.isRunning else { return }
            session.stopRunning()
            print("Eye tracking paused (display sleep)")
        }
    }

    private func resumeAfterDisplayWake() {
        // 无条件清除暂停标志；只要功能仍启用且会话没在跑就恢复。
        // 之前这里 guard pausedForDisplaySleep 导致：系统深睡时会话被系统
        // 直接停掉（标志未置位），唤醒后永远不再恢复，只能重启 app。
        pausedForDisplaySleep = false
        guard isActive else { return }
        captureSessionQueue.async { [weak self] in
            guard let self = self, let session = self.captureSession, !session.isRunning else { return }
            session.startRunning()
            self.markFrameReceived()
            print("Eye tracking resumed (display wake)")
        }
    }

    // MARK: - Session Recovery

    private func setupSessionObservers(for session: AVCaptureSession) {
        removeSessionObservers()
        let nc = NotificationCenter.default

        // 会话运行时错误（如深睡后摄像头断电、Continuity Camera 断连）
        let errorToken = nc.addObserver(
            forName: .AVCaptureSessionRuntimeError,
            object: session,
            queue: .main
        ) { [weak self] notification in
            let error = notification.userInfo?[AVCaptureSessionErrorKey] as? AVError
            print("Capture session runtime error: \(String(describing: error))")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                self?.restartCaptureSessionIfNeeded(reason: "runtime error")
            }
        }
        sessionObservers.append(errorToken)

        // 会话中断结束（如其他 app 释放了摄像头）
        let interruptionEndedToken = nc.addObserver(
            forName: .AVCaptureSessionInterruptionEnded,
            object: session,
            queue: .main
        ) { [weak self] _ in
            self?.restartCaptureSessionIfNeeded(reason: "interruption ended")
        }
        sessionObservers.append(interruptionEndedToken)
    }

    private func removeSessionObservers() {
        for token in sessionObservers {
            NotificationCenter.default.removeObserver(token)
        }
        sessionObservers.removeAll()
    }

    private func restartCaptureSessionIfNeeded(reason: String) {
        guard isActive, !pausedForDisplaySleep, !isStoppingTracking else { return }
        captureSessionQueue.async { [weak self] in
            guard let self = self, let session = self.captureSession else { return }
            if session.isRunning {
                session.stopRunning()
            }
            session.startRunning()
            self.markFrameReceived()
            print("Capture session restarted (\(reason))")
        }
    }

    // MARK: - Watchdog

    private func markFrameReceived() {
        frameTimeLock.lock()
        lastFrameTime = Date()
        frameTimeLock.unlock()
    }

    private func timeSinceLastFrame() -> TimeInterval {
        frameTimeLock.lock()
        defer { frameTimeLock.unlock() }
        return Date().timeIntervalSince(lastFrameTime)
    }

    /// 必须在主线程调用
    private func startWatchdog() {
        stopWatchdog()
        let timer = Timer.scheduledTimer(withTimeInterval: watchdogInterval, repeats: true) { [weak self] _ in
            self?.watchdogTick()
        }
        // 大 tolerance 允许系统合并定时器唤醒，降低功耗
        timer.tolerance = watchdogInterval / 3
        watchdogTimer = timer
    }

    private func stopWatchdog() {
        watchdogTimer?.invalidate()
        watchdogTimer = nil
    }

    private func watchdogTick() {
        guard isActive, !pausedForDisplaySleep, !isStoppingTracking else { return }
        if timeSinceLastFrame() > frameStaleThreshold {
            print("Watchdog: no camera frames for \(Int(frameStaleThreshold))s+, restarting capture session")
            // 先刷新时间戳，避免重启期间下一个 tick 重复触发
            markFrameReceived()
            restartCaptureSessionIfNeeded(reason: "watchdog")
        }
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

        // 移除 block-based 显示器睡眠监听 token（self 不是这些观察者，
        // 必须通过 token 移除）
        let workspaceNC = NSWorkspace.shared.notificationCenter
        for token in notificationObservers {
            workspaceNC.removeObserver(token)
        }
        notificationObservers.removeAll()

        removeSessionObservers()
        watchdogTimer?.invalidate()
        watchdogTimer = nil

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
                self.markFrameReceived()

                DispatchQueue.main.async {
                    self.isActive = true
                    self.startWatchdog()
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

        DispatchQueue.main.async { [weak self] in
            self?.stopWatchdog()
        }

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

            stopWatchdog()
            removeSessionObservers()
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
        // 用最小可行的分辨率减少 ISP 开销和后续 Vision 计算量。
        // .cif352x288 在 macOS 上对面部 landmark 检测仍然完全够用。
        if session.canSetSessionPreset(.cif352x288) {
            session.sessionPreset = .cif352x288
        } else if session.canSetSessionPreset(.low) {
            session.sessionPreset = .low
        } else {
            session.sessionPreset = .medium
        }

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

        // 锁帧率到 captureFrameRate（默认 10fps），从硬件层就不再请求 30fps 帧。
        // 这是 M-series Mac 上眼动追踪能耗最大的优化点。
        configureFrameRate(for: device, fps: captureFrameRate)

        let videoOutput = AVCaptureVideoDataOutput()
        videoOutput.setSampleBufferDelegate(self, queue: videoDataOutputQueue)
        videoOutput.alwaysDiscardsLateVideoFrames = true
        // YpCbCr (NV12) 比 BGRA 节省 ~62% 内存带宽；Vision 完全支持。
        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        ]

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
        setupSessionObservers(for: session)
    }

    /// 通过 lockForConfiguration 把摄像头硬件锁定到 fps，避免 30fps 时
    /// ISP / 编码 / 后续 Vision 全链路的多余开销。
    private func configureFrameRate(for device: AVCaptureDevice, fps: Int32) {
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }

            let frameDuration = CMTime(value: 1, timescale: fps)

            // 不是所有 device format 都支持任意 fps，需要匹配支持的范围。
            let supportsRate = device.activeFormat.videoSupportedFrameRateRanges.contains { range in
                CMTimeCompare(frameDuration, range.minFrameDuration) >= 0 &&
                CMTimeCompare(frameDuration, range.maxFrameDuration) <= 0
            }

            if supportsRate {
                device.activeVideoMinFrameDuration = frameDuration
                device.activeVideoMaxFrameDuration = frameDuration
                print("Camera locked to \(fps) fps")
            } else if let range = device.activeFormat.videoSupportedFrameRateRanges.first {
                // 退而求其次：用支持的最低 fps
                device.activeVideoMinFrameDuration = range.maxFrameDuration
                device.activeVideoMaxFrameDuration = range.maxFrameDuration
                let actualFps = Int(round(1.0 / CMTimeGetSeconds(range.maxFrameDuration)))
                print("Camera does not support \(fps) fps; using min supported \(actualFps) fps")
            }
        } catch {
            print("Failed to lock camera frame rate: \(error.localizedDescription)")
        }
    }

    // MARK: - AVCaptureVideoDataOutputSampleBufferDelegate

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        markFrameReceived()

        frameCounter += 1
        if frameCounter % currentProcessingInterval != 0 {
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

        publishFaceMetricsIfNeeded(faceObservation)

        #if DEBUG
        if frameCounter % 30 == 0 {
            print("Left EAR: \(leftEAR), Right EAR: \(rightEAR), Average EAR: \(avgEAR), Eyes Open: \(eyesOpen)")
        }
        #endif

        updateEyeState(eyesOpen)
    }

    // MARK: - Face Metrics Publishing (for posture detection)

    private var metricsFrameCounter = 0
    // 已处理帧约 5fps，每 5 帧发布一次 ≈ 1Hz；姿势变化慢，够用且省电
    private let metricsPublishInterval = 5

    private func publishFaceMetricsIfNeeded(_ observation: VNFaceObservation) {
        metricsFrameCounter += 1
        guard metricsFrameCounter % metricsPublishInterval == 0 else { return }

        // 鼻部关键点均值相对人脸框中线（0.5）的偏移；landmark 点坐标
        // 本身就在人脸框归一化空间内
        var noseOffset: Double? = nil
        if let nosePoints = observation.landmarks?.nose?.normalizedPoints, !nosePoints.isEmpty {
            let meanX = nosePoints.reduce(0.0) { $0 + Double($1.x) } / Double(nosePoints.count)
            noseOffset = meanX - 0.5
        }

        let metrics = FaceMetrics(
            boundingBoxHeight: Double(observation.boundingBox.height),
            boundingBoxCenterY: Double(observation.boundingBox.midY),
            boundingBoxCenterX: Double(observation.boundingBox.midX),
            noseOffsetX: noseOffset,
            eyeDistance: eyeCenterDistance(observation),
            pitch: observation.pitch?.doubleValue,
            timestamp: Date()
        )

        DispatchQueue.main.async { [weak self] in
            self?.latestFaceMetrics = metrics
        }
    }

    /// 双眼中心在图像归一化空间中的欧氏距离。
    /// landmark 点在人脸框归一化空间内，需先映射回图像空间
    private func eyeCenterDistance(_ observation: VNFaceObservation) -> Double? {
        guard let leftPoints = observation.landmarks?.leftEye?.normalizedPoints,
              let rightPoints = observation.landmarks?.rightEye?.normalizedPoints,
              !leftPoints.isEmpty, !rightPoints.isEmpty else {
            return nil
        }

        let box = observation.boundingBox

        func imageSpaceCenter(_ points: [CGPoint]) -> (x: Double, y: Double) {
            let meanX = points.reduce(0.0) { $0 + Double($1.x) } / Double(points.count)
            let meanY = points.reduce(0.0) { $0 + Double($1.y) } / Double(points.count)
            return (Double(box.minX) + meanX * Double(box.width),
                    Double(box.minY) + meanY * Double(box.height))
        }

        let left = imageSpaceCenter(leftPoints)
        let right = imageSpaceCenter(rightPoints)
        let dx = left.x - right.x
        let dy = left.y - right.y
        return (dx * dx + dy * dy).squareRoot()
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

        // 开始/恢复有效追踪时间
        startValidTracking()

        // 检测眨眼：从睁眼 -> 闭眼 -> 睁眼 算一次眨眼
        if let previousState = previousEyeStateForBlink {
            if previousState && !currentEyeState {
                // 眼睛从睁开变为闭上，进入眨眼周期
                isInBlinkCycle = true
            } else if !previousState && currentEyeState && isInBlinkCycle {
                // 眼睛从闭上变为睁开，且在眨眼周期中，计为一次眨眼
                blinkCount += 1
                isInBlinkCycle = false
                print("Blink detected! Total blinks: \(blinkCount)")
            }
        }
        previousEyeStateForBlink = currentEyeState

        DispatchQueue.main.async { [weak self] in
            if self?.isEyeOpen != currentEyeState {
                self?.isEyeOpen = currentEyeState
                print("Eye state changed to: \(currentEyeState ? "OPEN" : "CLOSED")")
            }
        }
    }

    private func pauseEyeTracking(reason: String) {
        // 暂停有效追踪时间（无法检测到眼睛时不计入有效时间）
        pauseValidTracking()

        // 重置眨眼周期状态
        isInBlinkCycle = false

        // 所有 consecutiveFailureCount 的访问统一在主线程，避免竞态
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            self.consecutiveFailureCount += 1

            if self.isEyeOpen {
                print("Pausing eye tracking: \(reason)")
                self.isEyeOpen = false
            }

            self.lastDetectionFailureReason = reason

            // 检测不到人脸时清空几何信息，让姿势检测知道用户不在。
            // 贴近屏幕时 Vision 会间歇性单帧失败，立即发布 nil 会打断
            // 下游的持续计时，因此等连续失败几帧（~0.6s）后再发布
            if self.consecutiveFailureCount >= 3 && self.latestFaceMetrics != nil {
                self.latestFaceMetrics = nil
            }

            // 如果连续失败次数超过阈值，设置 eyesNotDetected 标志
            if self.consecutiveFailureCount >= self.failureThreshold && !self.eyesNotDetected {
                self.eyesNotDetected = true
                // 人不在屏幕前：把 Vision 处理降到 ~1fps 省电
                self.currentProcessingInterval = self.idleFrameProcessingInterval
                print("Eyes not detected for extended period: \(reason) - throttling to low-power detection")
            }
        }
    }

    private func resetDetectionFailure() {
        // 所有 consecutiveFailureCount 的访问统一在主线程，避免竞态
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            guard self.consecutiveFailureCount > 0 else { return }

            self.consecutiveFailureCount = 0
            if self.eyesNotDetected {
                self.eyesNotDetected = false
                self.lastDetectionFailureReason = ""
                // 用户回来了：恢复正常检测频率
                self.currentProcessingInterval = self.frameProcessingInterval
                print("Eyes detection restored")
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
                        // 新摄像头也要加上同样的帧率限制
                        self.configureFrameRate(for: newDevice, fps: self.captureFrameRate)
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

    // MARK: - Blink Statistics Methods

    /// 开始或恢复有效追踪时间
    private func startValidTracking() {
        if !isValidlyTracking {
            isValidlyTracking = true
            validTrackingStartTime = Date()
            print("Valid tracking started/resumed")
        }
    }

    /// 暂停有效追踪时间，并累计已追踪的时间
    private func pauseValidTracking() {
        if isValidlyTracking, let startTime = validTrackingStartTime {
            let elapsed = Date().timeIntervalSince(startTime)
            totalValidTrackingTime += elapsed
            isValidlyTracking = false
            validTrackingStartTime = nil
            print("Valid tracking paused. Added \(String(format: "%.1f", elapsed))s, total: \(String(format: "%.1f", totalValidTrackingTime))s")
        }
    }

    /// 获取眨眼统计数据
    /// - Returns: 元组包含：眨眼次数、每分钟平均眨眼次数、有效追踪分钟数
    func getBlinkStatistics() -> (blinkCount: Int, blinksPerMinute: Double, validMinutes: Double) {
        // 计算当前有效追踪时间（包括正在进行的追踪）
        var currentValidTime = totalValidTrackingTime
        if isValidlyTracking, let startTime = validTrackingStartTime {
            currentValidTime += Date().timeIntervalSince(startTime)
        }

        let validMinutes = currentValidTime / 60.0

        // 计算每分钟眨眼次数
        let blinksPerMinute: Double
        if validMinutes > 0 {
            blinksPerMinute = Double(blinkCount) / validMinutes
        } else {
            blinksPerMinute = 0
        }

        print("Blink statistics: \(blinkCount) blinks in \(String(format: "%.1f", validMinutes)) minutes = \(String(format: "%.1f", blinksPerMinute)) blinks/min")

        return (blinkCount, blinksPerMinute, validMinutes)
    }

    /// 重置眨眼统计数据（开始新的工作周期时调用）
    func resetBlinkStatistics() {
        // 先暂停当前追踪以累计时间
        pauseValidTracking()

        // 重置所有统计数据
        blinkCount = 0
        totalValidTrackingTime = 0
        previousEyeStateForBlink = nil
        isInBlinkCycle = false

        print("Blink statistics reset")

        // 如果当前正在追踪，重新开始
        if isActive && !eyesNotDetected {
            startValidTracking()
        }
    }
}
