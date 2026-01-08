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

    // EAR (Eye Aspect Ratio) sensitivity constants
    static let defaultEARSensitivity: Double = 0.16 // medium sensitivity
    static let minEARSensitivity: Double = 0.1 // high sensitivity (lower threshold = more sensitive)
    static let maxEARSensitivity: Double = 0.22 // low sensitivity

    // 眨眼图标样式
    static let defaultBlinkIconStyle: String = "eye" // eye, cat, runner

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

    // MARK: - Color Temperature (色温调节)
    static let defaultColorTempEnabled: Bool = false
    static let defaultDayTemperature: Int = 6500 // Kelvin
    static let defaultNightTemperature: Int = 4000 // Kelvin
    static let minTemperature: Int = 2700 // Warm
    static let maxTemperature: Int = 6500 // Cool/Normal

    static let defaultSunriseHour: Int = 6
    static let defaultSunriseMinute: Int = 30
    static let defaultSunsetHour: Int = 18
    static let defaultSunsetMinute: Int = 30

    static let defaultUseAutoLocation: Bool = false
    static let defaultTransitionDuration: Int = 60 // minutes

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

        // Break Reminder
        static let breakReminderEnabled = "breakReminderEnabled"
        static let workInterval = "workInterval"
        static let breakDuration = "breakDuration"
        static let breakReminderTitle = "breakReminderTitle"
        static let breakReminderSubtitle = "breakReminderSubtitle"
        static let breakReminderImagePath = "breakReminderImagePath"
        static let timerStyle = "timerStyle"

        // Color Temperature
        static let colorTempEnabled = "colorTempEnabled"
        static let dayTemperature = "dayTemperature"
        static let nightTemperature = "nightTemperature"
        static let useAutoLocation = "useAutoLocation"
        static let sunriseHour = "sunriseHour"
        static let sunriseMinute = "sunriseMinute"
        static let sunsetHour = "sunsetHour"
        static let sunsetMinute = "sunsetMinute"
        static let transitionDuration = "transitionDuration"
    }

    // MARK: - URLs
    static let projectURL = URL(string: "https://github.com/your-username/VisionGuard")!
}
