//
//  PostureDetectionService.swift
//  VisionGuard
//
//  护眼卫士 - 颈前伸（探头看屏幕）检测服务
//
//  技术方案说明:
//  临床上颈前伸(Forward Head Posture)的金标准是侧面测量颅椎角
//  (CVA: C7椎体-耳屏连线与水平线的夹角, 正常 > 50°), 但前置摄像头
//  看不到侧面轮廓, 无法直接测量 CVA。
//
//  因此采用与 SitSense / Slouch Sniper / Posture Pal 等产品相同的
//  "基线对比法": 用户以良好坐姿校准基线后, 当面部在画面中的高度
//  相对基线显著放大(头部前伸/凑近屏幕导致)且持续数秒, 判定为颈前伸。
//
//  实现上完全复用眨眼检测已产生的 VNFaceObservation(由
//  EyeTrackingService 以 ~1Hz 发布 FaceMetrics), 不增加任何额外的
//  摄像头或 Vision 计算开销。
//
//  提醒方式: 复用 FadeService 的边缘渐变, 但使用独立的颜色(默认橙色)
//  并以"亮2.5秒/灭2.5秒"的脉冲循环显示, 与眨眼提醒(持续渐变直到眨眼)
//  在视觉上明确区分。
//

import Foundation
import Combine
import AppKit

class PostureDetectionService: ObservableObject {
    static let shared = PostureDetectionService()

    enum CalibrationState: Equatable {
        case idle
        case collecting(progress: Double)
        case done
        case failed(String)
    }

    /// 检测模式，由校准时的鼻尖偏移自动判定
    enum DetectionMode {
        /// 摄像头正对用户：以面部放大（凑近）为主信号
        case frontal
        /// 摄像头侧置（如多屏时 MacBook 在主显示器侧面）：
        /// 以人脸中心沿"前方"的水平位移为主信号，面积为辅助信号
        case side
    }

    // MARK: - Published Properties
    @Published var isPoorPosture: Bool = false
    @Published var calibrationState: CalibrationState = .idle
    /// 当前面部高度 / 基线的比例，用于设置界面的实时反馈；0 表示无数据
    @Published var currentRatio: Double = 0
    /// 侧置模式下当前的前伸位移（基线头高单位），正值 = 向屏幕前伸
    @Published var currentForwardDisplacement: Double = 0

    var isCalibrated: Bool {
        preferencesService.postureBaselineFaceHeight > 0
    }

    var detectionMode: DetectionMode {
        abs(preferencesService.postureBaselineNoseOffsetX) >= Constants.postureSideModeNoseOffsetThreshold
            ? .side : .frontal
    }

    // MARK: - Private Properties
    private let preferencesService = PreferencesService.shared
    private let fadeService = FadeService.shared
    private var cancellables = Set<AnyCancellable>()
    private var metricsCancellable: AnyCancellable?

    /// 由 StatusBarController 在创建摄像头服务时注入
    weak var eyeTrackingService: EyeTrackingService? {
        didSet {
            if eyeTrackingService !== oldValue {
                subscribeToMetrics()
            }
        }
    }

    // 持续状态跟踪（进入/退出不良姿势都要求持续数秒，过滤瞬时动作）
    private var poorSince: Date?
    private var recoveredSince: Date?
    /// 最近一次成功收到人脸数据的时间，用于人脸丢失宽限期判定
    private var lastFaceSeenAt: Date?

    // 校准采样
    private var calibrationHeightSamples: [Double] = []
    private var calibrationCenterYSamples: [Double] = []
    private var calibrationCenterXSamples: [Double] = []
    private var calibrationNoseOffsetSamples: [Double] = []
    private var calibrationEyeDistanceSamples: [Double] = []
    private var calibrationStart: Date?
    private var calibrationTimeoutWorkItem: DispatchWorkItem?

    // 提醒脉冲
    private var pulseTimer: Timer?
    private var pulseOffWorkItem: DispatchWorkItem?

    // MARK: - Initialization

    private init() {
        preferencesService.$postureReminderEnabled
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] enabled in
                if !enabled {
                    self?.resetDetectionState()
                }
            }
            .store(in: &cancellables)
    }

    private func subscribeToMetrics() {
        metricsCancellable?.cancel()
        metricsCancellable = nil

        guard let service = eyeTrackingService else {
            resetDetectionState()
            return
        }

        metricsCancellable = service.$latestFaceMetrics
            .receive(on: DispatchQueue.main)
            .sink { [weak self] metrics in
                self?.handleMetrics(metrics)
            }
    }

    // MARK: - Detection

    private func handleMetrics(_ metrics: FaceMetrics?) {
        if case .collecting = calibrationState {
            collectCalibrationSample(metrics)
            return
        }

        guard preferencesService.postureReminderEnabled else { return }

        let baseline = preferencesService.postureBaselineFaceHeight
        guard baseline > 0 else { return }

        guard let metrics = metrics else {
            // 人脸短暂丢失（贴得很近时 Vision 间歇性丢帧）不清状态——
            // 否则"持续超阈值"计时反复被打断，比例再高也永远不触发
            if let lastSeen = lastFaceSeenAt,
               Date().timeIntervalSince(lastSeen) < Constants.postureFaceLossGraceSeconds {
                return
            }

            // 丢失超过宽限期：认定用户离开/遮挡，完整清空状态
            if isPoorPosture {
                setPoorPosture(false)
            }
            poorSince = nil
            recoveredSince = nil
            if currentRatio != 0 {
                currentRatio = 0
            }
            if currentForwardDisplacement != 0 {
                currentForwardDisplacement = 0
            }
            return
        }

        lastFaceSeenAt = metrics.timestamp

        // 主信号1：距离比例（凑近摄像头方向）。
        // 首选双眼间距：俯仰旋转轴与双眼连线平行，抬头/低头投影长度不变；
        // 欧氏距离对歪头（roll）也不变；转头只会使其缩小（不会误触发）。
        // 人脸框高度会随抬头变大（面部更正对摄像头），是已知的误报源，
        // 仅在旧校准数据（无瞳距基线）时回退使用。
        let baselineEyeDistance = preferencesService.postureBaselineEyeDistance
        let ratio: Double
        if baselineEyeDistance > 0, let eyeDistance = metrics.eyeDistance {
            ratio = eyeDistance / baselineEyeDistance
        } else {
            ratio = metrics.boundingBoxHeight / baseline
        }
        currentRatio = ratio

        let sizeTrigger = preferencesService.postureSensitivity
        let sizeRecover = sizeTrigger - Constants.postureRecoverHysteresis

        var poorSignal = ratio >= sizeTrigger
        var recoverSignal = ratio <= sizeRecover

        // 主信号2（仅侧置模式）：人脸中心沿"前方"的水平位移。
        // 摄像头侧置时颈前伸是横穿画面的平移，面积几乎不变，
        // 位移才是主信号；面积比保留用于兜住朝摄像头一侧凑近的情况。
        if detectionMode == .side {
            let facingSign: Double = preferencesService.postureBaselineNoseOffsetX >= 0 ? 1.0 : -1.0
            let displacement = facingSign
                * (metrics.boundingBoxCenterX - preferencesService.postureBaselineFaceCenterX)
                / baseline  // 用基线头高归一化，与坐得远近无关
            currentForwardDisplacement = displacement

            let dispTrigger = (sizeTrigger - 1.0) * Constants.postureDisplacementSensitivityScale
            let dispRecover = dispTrigger
                - Constants.postureRecoverHysteresis * Constants.postureDisplacementSensitivityScale

            poorSignal = poorSignal || displacement >= dispTrigger
            recoverSignal = recoverSignal && displacement <= dispRecover
        } else if currentForwardDisplacement != 0 {
            currentForwardDisplacement = 0
        }

        let now = metrics.timestamp

        if !isPoorPosture {
            if poorSignal {
                if let since = poorSince {
                    if now.timeIntervalSince(since) >= Constants.postureTriggerSeconds {
                        setPoorPosture(true)
                    }
                } else {
                    poorSince = now
                }
            } else {
                poorSince = nil
            }
        } else {
            if recoverSignal {
                if let since = recoveredSince {
                    if now.timeIntervalSince(since) >= Constants.postureRecoverSeconds {
                        setPoorPosture(false)
                    }
                } else {
                    recoveredSince = now
                }
            } else {
                recoveredSince = nil
            }
        }
    }

    private func setPoorPosture(_ poor: Bool) {
        poorSince = nil
        recoveredSince = nil

        guard isPoorPosture != poor else { return }
        isPoorPosture = poor

        if poor {
            print("Poor posture detected (forward head) - starting posture reminder pulse")
            startReminderPulse()
        } else {
            print("Posture recovered - stopping posture reminder")
            stopReminderPulse()
        }
    }

    private func resetDetectionState() {
        poorSince = nil
        recoveredSince = nil
        lastFaceSeenAt = nil
        currentRatio = 0
        currentForwardDisplacement = 0
        if isPoorPosture {
            isPoorPosture = false
        }
        stopReminderPulse()
    }

    // MARK: - Reminder Pulse

    private func startReminderPulse() {
        stopReminderPulse()

        firePulse()

        let timer = Timer.scheduledTimer(withTimeInterval: Constants.posturePulsePeriod, repeats: true) { [weak self] _ in
            self?.firePulse()
        }
        timer.tolerance = 0.5
        pulseTimer = timer
    }

    private func firePulse() {
        fadeService.applyFade(mode: .posture)

        pulseOffWorkItem?.cancel()
        let off = DispatchWorkItem { [weak self] in
            self?.fadeService.removeFade(mode: .posture)
        }
        pulseOffWorkItem = off
        DispatchQueue.main.asyncAfter(deadline: .now() + Constants.posturePulseOnDuration, execute: off)
    }

    private func stopReminderPulse() {
        pulseTimer?.invalidate()
        pulseTimer = nil
        pulseOffWorkItem?.cancel()
        pulseOffWorkItem = nil
        fadeService.removeFade(mode: .posture)
    }

    // MARK: - Calibration

    /// 开始校准：用户保持良好坐姿，采样数秒取面部高度平均值作为基线
    func startCalibration() {
        guard eyeTrackingService?.isActive == true else {
            calibrationState = .failed("摄像头未运行，请先在菜单栏启用眨眼提醒或颈前伸提醒")
            return
        }

        calibrationHeightSamples = []
        calibrationCenterYSamples = []
        calibrationCenterXSamples = []
        calibrationNoseOffsetSamples = []
        calibrationEyeDistanceSamples = []
        calibrationStart = Date()
        calibrationState = .collecting(progress: 0)

        // 超时保护：指标流中断（如一直检测不到人脸）时也能结束校准
        calibrationTimeoutWorkItem?.cancel()
        let timeout = DispatchWorkItem { [weak self] in
            guard let self = self, case .collecting = self.calibrationState else { return }
            self.finishCalibration()
        }
        calibrationTimeoutWorkItem = timeout
        DispatchQueue.main.asyncAfter(
            deadline: .now() + Constants.postureCalibrationSeconds + 3.0,
            execute: timeout
        )
    }

    private func collectCalibrationSample(_ metrics: FaceMetrics?) {
        guard let start = calibrationStart else { return }

        if let metrics = metrics {
            calibrationHeightSamples.append(metrics.boundingBoxHeight)
            calibrationCenterYSamples.append(metrics.boundingBoxCenterY)
            calibrationCenterXSamples.append(metrics.boundingBoxCenterX)
            if let noseOffset = metrics.noseOffsetX {
                calibrationNoseOffsetSamples.append(noseOffset)
            }
            if let eyeDistance = metrics.eyeDistance {
                calibrationEyeDistanceSamples.append(eyeDistance)
            }
        }

        let elapsed = Date().timeIntervalSince(start)
        calibrationState = .collecting(progress: min(1.0, elapsed / Constants.postureCalibrationSeconds))

        if elapsed >= Constants.postureCalibrationSeconds {
            finishCalibration()
        }
    }

    private func finishCalibration() {
        calibrationTimeoutWorkItem?.cancel()
        calibrationTimeoutWorkItem = nil
        calibrationStart = nil

        guard calibrationHeightSamples.count >= 2 else {
            calibrationState = .failed("校准期间未检测到人脸，请正对摄像头、光线充足后重试")
            return
        }

        let avgHeight = calibrationHeightSamples.reduce(0, +) / Double(calibrationHeightSamples.count)
        let avgCenterY = calibrationCenterYSamples.reduce(0, +) / Double(calibrationCenterYSamples.count)
        let avgCenterX = calibrationCenterXSamples.reduce(0, +) / Double(calibrationCenterXSamples.count)
        let avgNoseOffset = calibrationNoseOffsetSamples.isEmpty
            ? 0
            : calibrationNoseOffsetSamples.reduce(0, +) / Double(calibrationNoseOffsetSamples.count)
        let avgEyeDistance = calibrationEyeDistanceSamples.isEmpty
            ? 0
            : calibrationEyeDistanceSamples.reduce(0, +) / Double(calibrationEyeDistanceSamples.count)

        preferencesService.postureBaselineFaceHeight = avgHeight
        preferencesService.postureBaselineFaceCenterY = avgCenterY
        preferencesService.postureBaselineFaceCenterX = avgCenterX
        preferencesService.postureBaselineNoseOffsetX = avgNoseOffset
        preferencesService.postureBaselineEyeDistance = avgEyeDistance

        calibrationState = .done
        resetDetectionState()

        let mode = detectionMode == .side ? "side" : "frontal"
        print("Posture baseline calibrated: eyeDistance=\(String(format: "%.4f", avgEyeDistance)), faceHeight=\(String(format: "%.4f", avgHeight)), centerX=\(String(format: "%.4f", avgCenterX)), noseOffset=\(String(format: "%.3f", avgNoseOffset)) -> \(mode) mode (\(calibrationHeightSamples.count) samples)")
    }

    /// 清除校准基线
    func clearCalibration() {
        preferencesService.postureBaselineFaceHeight = 0
        preferencesService.postureBaselineFaceCenterY = 0
        preferencesService.postureBaselineFaceCenterX = 0
        preferencesService.postureBaselineNoseOffsetX = 0
        preferencesService.postureBaselineEyeDistance = 0
        calibrationState = .idle
        resetDetectionState()
    }
}
