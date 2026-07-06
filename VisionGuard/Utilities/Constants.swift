//
//  Constants.swift
//  VisionGuard
//
//  护眼卫士 - macOS护眼应用
//

import Foundation
import SwiftUI

enum Constants {
    // MARK: - App Info
    static let appName = "VisionGuard"
    static let appVersion = "1.0.0"

    // MARK: - Blink Reminder (眨眼提醒)
    static let defaultBlinkReminderEnabled: Bool = false
    static let defaultBlinkThreshold: Double = 6.0 // seconds without blink before reminder
    static let minBlinkThreshold: Double = 3.0
    static let maxBlinkThreshold: Double = 12.0

    static let defaultFadeSpeed: Double = 3.0 // seconds for fade animation
    static let minFadeSpeed: Double = 1.0
    static let maxFadeSpeed: Double = 5.0

    static let defaultFadeColor: NSColor = .black

    // 渐变覆盖范围：边缘向内覆盖的比例（0.2 = 每边20%，中心60%不变色）
    static let defaultFadeCoverage: Double = 0.2
    static let minFadeCoverage: Double = 0.1
    static let maxFadeCoverage: Double = 0.45

    // 渐变最大不透明度（边缘最深处的透明度）
    static let defaultFadeOpacity: Double = 0.6
    static let minFadeOpacity: Double = 0.2
    static let maxFadeOpacity: Double = 1.0

    // EAR (Eye Aspect Ratio) sensitivity constants
    static let defaultEARSensitivity: Double = 0.16 // medium sensitivity
    static let minEARSensitivity: Double = 0.1 // high sensitivity (lower threshold = more sensitive)
    static let maxEARSensitivity: Double = 0.22 // low sensitivity

    // 眨眼图标样式
    static let defaultBlinkIconStyle: String = "eye" // eye, cat, parrot

    // MARK: - Posture Reminder (颈前伸提醒)
    // 临床上颈前伸用侧面颅椎角(CVA)衡量，但前置摄像头看不到侧面轮廓。
    // 采用基线对比法：校准良好坐姿时的面部大小，之后面部在画面中明显放大
    // （凑近屏幕/头前伸）且持续数秒即判定为颈前伸。
    static let defaultPostureReminderEnabled: Bool = false
    static let defaultPostureFadeColor: NSColor = .systemOrange
    // 触发阈值：当前面部高度 / 基线面部高度。1.2 ≈ 距离屏幕近了 ~17%
    static let defaultPostureSensitivity: Double = 1.2
    static let minPostureSensitivity: Double = 1.10 // 更灵敏
    static let maxPostureSensitivity: Double = 1.40 // 更迟钝
    // 比例持续超阈值多久才触发（过滤前倾捡东西等短暂动作）
    static let postureTriggerSeconds: Double = 4.0
    // 恢复判定：比例回落到 (阈值 - 滞回量) 以下并持续数秒
    static let postureRecoverSeconds: Double = 3.0
    static let postureRecoverHysteresis: Double = 0.06
    // 校准采样时长
    static let postureCalibrationSeconds: Double = 3.0

    // 人脸短暂丢失的宽限期：贴近屏幕时 Vision 会间歇性丢帧，若一丢帧
    // 就重置"持续超阈值"计时，比例再高也永远凑不满触发时长。
    // 丢失超过宽限期才认定用户离开并清空检测状态
    static let postureFaceLossGraceSeconds: Double = 5.0

    // 侧置摄像头模式（多屏场景：MacBook 放在主显示器侧面）
    // 侧脸时鼻尖投影偏向面部朝向一侧；校准时鼻尖相对人脸框中线的
    // 水平偏移超过该值（人脸框宽度比例）即判定摄像头为侧置
    static let postureSideModeNoseOffsetThreshold: Double = 0.08
    // 侧置模式的前伸位移阈值 = (postureSensitivity - 1.0) × 该系数，
    // 单位为基线头高。默认灵敏度 1.2 → 0.35 头高 ≈ 前伸 7-8cm
    static let postureDisplacementSensitivityScale: Double = 1.75
    // 姿势提醒脉冲：亮 posturePulseOnDuration 秒，周期 posturePulsePeriod 秒
    static let posturePulsePeriod: Double = 5.0
    static let posturePulseOnDuration: Double = 2.5

    // MARK: - Break Reminder (休息提醒 - 20-20-20规则)
    static let defaultBreakReminderEnabled: Bool = false
    static let defaultWorkInterval: Int = 20 // minutes
    static let minWorkInterval: Int = 10
    static let maxWorkInterval: Int = 60

    static let defaultBreakDuration: Int = 30 // seconds
    static let minBreakDuration: Int = 30
    static let maxBreakDuration: Int = 120 // 2分钟

    static let defaultSnoozeDuration: Int = 5 // minutes

    // 自定义休息提醒内容
    static let defaultBreakReminderTitle: String = "休息一下"
    static let defaultBreakReminderSubtitle: String = "请看向远处，让眼睛放松"

    // 计时器样式
    static let defaultTimerStyle: String = "circle" // circle, flipClock

    // MARK: - Animation Constants
    static let fadeInDuration: Double = 1.0
    static let fadeOutDuration: Double = 0.05 // Instant fade out (50ms)
    static let fadeTimeoutDuration: Double = 6.0 // Auto-disable after 6 seconds of continuous fade

    // MARK: - UserDefaults Keys
    enum UserDefaultsKeys {
        // General
        static let hasShownOnboarding = "hasShownOnboarding"
        static let launchAtLogin = "launchAtLogin"

        // Blink Reminder
        static let blinkReminderEnabled = "blinkReminderEnabled"
        static let blinkThreshold = "blinkThreshold"
        static let fadeSpeed = "fadeSpeed"
        static let fadeColor = "fadeColor"
        static let earSensitivity = "earSensitivity"
        static let selectedCameraID = "selectedCameraID"
        static let blinkIconStyle = "blinkIconStyle"
        static let customOpenEyeIconPath = "customOpenEyeIconPath"
        static let customClosedEyeIconPath = "customClosedEyeIconPath"
        static let fadeCoverage = "fadeCoverage"
        static let fadeOpacity = "fadeOpacity"

        // Posture Reminder
        static let postureReminderEnabled = "postureReminderEnabled"
        static let postureFadeColor = "postureFadeColor"
        static let postureSensitivity = "postureSensitivity"
        static let postureBaselineFaceHeight = "postureBaselineFaceHeight"
        static let postureBaselineFaceCenterY = "postureBaselineFaceCenterY"
        static let postureBaselineFaceCenterX = "postureBaselineFaceCenterX"
        static let postureBaselineNoseOffsetX = "postureBaselineNoseOffsetX"
        static let postureBaselineEyeDistance = "postureBaselineEyeDistance"

        // Break Reminder
        static let breakReminderEnabled = "breakReminderEnabled"
        static let workInterval = "workInterval"
        static let breakDuration = "breakDuration"
        static let breakReminderTitle = "breakReminderTitle"
        static let breakReminderSubtitle = "breakReminderSubtitle"
        static let breakReminderImagePath = "breakReminderImagePath"
        static let timerStyle = "timerStyle"
        static let customMinBreakDuration = "customMinBreakDuration"
        static let customMaxBreakDuration = "customMaxBreakDuration"
    }

    // MARK: - URLs
    static let projectURL = URL(string: "https://github.com/your-username/VisionGuard")!
}
