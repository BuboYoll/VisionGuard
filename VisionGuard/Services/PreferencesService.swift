//
//  PreferencesService.swift
//  VisionGuard
//
//  护眼卫士 - macOS护眼应用
//

import Foundation
import SwiftUI
import Combine

class PreferencesService: ObservableObject {
    static let shared = PreferencesService()

    private let defaults = UserDefaults.standard
    private var cancellables = Set<AnyCancellable>()
    private var shouldSkipSaving = false

    // MARK: - General Settings
    @Published var hasShownOnboarding: Bool = false
    @Published var launchAtLogin: Bool = false

    // MARK: - Blink Reminder Settings (眨眼提醒)
    @Published var blinkReminderEnabled: Bool = Constants.defaultBlinkReminderEnabled
    @Published var blinkThreshold: Double = Constants.defaultBlinkThreshold {
        didSet {
            let normalizedValue = round(blinkThreshold)
            if normalizedValue != blinkThreshold {
                DispatchQueue.main.async {
                    self.blinkThreshold = normalizedValue
                }
            }
        }
    }
    @Published var fadeSpeed: Double = Constants.defaultFadeSpeed {
        didSet {
            let normalizedValue = round(fadeSpeed)
            if normalizedValue != fadeSpeed {
                DispatchQueue.main.async {
                    self.fadeSpeed = normalizedValue
                }
            }
        }
    }
    @Published var fadeColor: NSColor = Constants.defaultFadeColor
    @Published var earSensitivity: Double = Constants.defaultEARSensitivity {
        didSet {
            // Normalize to one of three discrete values (low, medium, high)
            let range = Constants.maxEARSensitivity - Constants.minEARSensitivity
            let step = range / 2.0
            var normalizedValue: Double
            let relative = earSensitivity - Constants.minEARSensitivity

            if relative < step * 0.5 {
                normalizedValue = Constants.minEARSensitivity
            } else if relative < step * 1.5 {
                normalizedValue = Constants.minEARSensitivity + step
            } else {
                normalizedValue = Constants.maxEARSensitivity
            }

            if normalizedValue != earSensitivity {
                DispatchQueue.main.async {
                    self.earSensitivity = normalizedValue
                }
            }
        }
    }
    @Published var fadeCoverage: Double = Constants.defaultFadeCoverage {
        didSet {
            let clamped = max(Constants.minFadeCoverage, min(Constants.maxFadeCoverage, fadeCoverage))
            if clamped != fadeCoverage {
                DispatchQueue.main.async { self.fadeCoverage = clamped }
            }
        }
    }
    @Published var fadeOpacity: Double = Constants.defaultFadeOpacity {
        didSet {
            let clamped = max(Constants.minFadeOpacity, min(Constants.maxFadeOpacity, fadeOpacity))
            if clamped != fadeOpacity {
                DispatchQueue.main.async { self.fadeOpacity = clamped }
            }
        }
    }
    @Published var selectedCameraID: String? = nil
    @Published var blinkIconStyle: String = Constants.defaultBlinkIconStyle  // eye, cat, parrot, custom
    @Published var customOpenEyeIconPath: String? = nil  // 自定义睁眼图标路径
    @Published var customClosedEyeIconPath: String? = nil  // 自定义闭眼图标路径

    // MARK: - Posture Reminder Settings (颈前伸提醒)
    @Published var postureReminderEnabled: Bool = Constants.defaultPostureReminderEnabled
    @Published var postureFadeColor: NSColor = Constants.defaultPostureFadeColor
    @Published var postureSensitivity: Double = Constants.defaultPostureSensitivity {
        didSet {
            let clamped = max(Constants.minPostureSensitivity, min(Constants.maxPostureSensitivity, postureSensitivity))
            if clamped != postureSensitivity {
                DispatchQueue.main.async { self.postureSensitivity = clamped }
            }
        }
    }
    /// 校准的基线面部高度（Vision 归一化坐标），0 表示未校准
    @Published var postureBaselineFaceHeight: Double = 0
    /// 校准的基线面部中心Y（归一化），供后续加入"头部下沉"信号使用
    @Published var postureBaselineFaceCenterY: Double = 0

    // MARK: - Break Reminder Settings (休息提醒)
    @Published var breakReminderEnabled: Bool = Constants.defaultBreakReminderEnabled
    @Published var showBlinkStatistics: Bool = false  // 是否在休息时显示眨眼统计
    @Published var workInterval: Int = Constants.defaultWorkInterval {
        didSet {
            let clamped = max(Constants.minWorkInterval, min(Constants.maxWorkInterval, workInterval))
            if clamped != workInterval {
                DispatchQueue.main.async {
                    self.workInterval = clamped
                }
            }
        }
    }
    @Published var customMinBreakDuration: Int = Constants.minBreakDuration  // 用户自定义最小休息时长
    @Published var customMaxBreakDuration: Int = Constants.maxBreakDuration  // 用户自定义最大休息时长
    @Published var breakDuration: Int = Constants.defaultBreakDuration {
        didSet {
            let clamped = max(customMinBreakDuration, min(customMaxBreakDuration, breakDuration))
            if clamped != breakDuration {
                DispatchQueue.main.async {
                    self.breakDuration = clamped
                }
            }
        }
    }
    // 自定义休息提醒内容
    @Published var breakReminderTitle: String = Constants.defaultBreakReminderTitle
    @Published var breakReminderSubtitle: String = Constants.defaultBreakReminderSubtitle
    @Published var breakReminderImagePath: String? = nil  // nil 表示使用默认图标
    @Published var timerStyle: String = Constants.defaultTimerStyle  // circle, flipClock

    // MARK: - Color Temperature Settings (色温调节)
    @Published var colorTempEnabled: Bool = Constants.defaultColorTempEnabled
    @Published var colorTempAutoMode: Bool = Constants.defaultColorTempAutoMode  // false = 手动, true = 自动
    @Published var manualTemperature: Int = Constants.defaultManualTemperature {
        didSet {
            let clamped = max(Constants.minTemperature, min(Constants.maxTemperature, manualTemperature))
            if clamped != manualTemperature {
                DispatchQueue.main.async {
                    self.manualTemperature = clamped
                }
            }
        }
    }
    @Published var dayTemperature: Int = Constants.defaultDayTemperature {
        didSet {
            let clamped = max(Constants.minTemperature, min(Constants.maxTemperature, dayTemperature))
            if clamped != dayTemperature {
                DispatchQueue.main.async {
                    self.dayTemperature = clamped
                }
            }
        }
    }
    @Published var nightTemperature: Int = Constants.defaultNightTemperature {
        didSet {
            let clamped = max(Constants.minTemperature, min(Constants.maxTemperature, nightTemperature))
            if clamped != nightTemperature {
                DispatchQueue.main.async {
                    self.nightTemperature = clamped
                }
            }
        }
    }
    @Published var useAutoLocation: Bool = Constants.defaultUseAutoLocation
    @Published var sunriseHour: Int = Constants.defaultSunriseHour
    @Published var sunriseMinute: Int = Constants.defaultSunriseMinute
    @Published var sunsetHour: Int = Constants.defaultSunsetHour
    @Published var sunsetMinute: Int = Constants.defaultSunsetMinute
    @Published var transitionDuration: Int = Constants.defaultTransitionDuration

    // MARK: - Initialization
    private init() {
        loadPreferences()
        setupPropertyObservers()
    }

    // MARK: - Load Preferences
    private func loadPreferences() {
        // General
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.hasShownOnboarding) as? Bool {
            hasShownOnboarding = stored
        }
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.launchAtLogin) as? Bool {
            launchAtLogin = stored
        }

        // Blink Reminder
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.blinkReminderEnabled) as? Bool {
            blinkReminderEnabled = stored
        }
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.blinkThreshold) as? Double {
            blinkThreshold = round(stored)
        }
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.fadeSpeed) as? Double {
            fadeSpeed = round(stored)
        }
        if let colorData = defaults.data(forKey: Constants.UserDefaultsKeys.fadeColor),
           let color = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: colorData) {
            fadeColor = color
        }
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.fadeCoverage) as? Double {
            fadeCoverage = max(Constants.minFadeCoverage, min(Constants.maxFadeCoverage, stored))
        }
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.fadeOpacity) as? Double {
            fadeOpacity = max(Constants.minFadeOpacity, min(Constants.maxFadeOpacity, stored))
        }
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.earSensitivity) as? Double {
            // Discretize the stored EAR sensitivity value
            let range = Constants.maxEARSensitivity - Constants.minEARSensitivity
            let step = range / 2.0
            let relative = stored - Constants.minEARSensitivity
            if relative < step * 0.5 {
                earSensitivity = Constants.minEARSensitivity
            } else if relative < step * 1.5 {
                earSensitivity = Constants.minEARSensitivity + step
            } else {
                earSensitivity = Constants.maxEARSensitivity
            }
        }
        if let stored = defaults.string(forKey: Constants.UserDefaultsKeys.selectedCameraID) {
            selectedCameraID = stored
        }
        if let stored = defaults.string(forKey: Constants.UserDefaultsKeys.blinkIconStyle) {
            blinkIconStyle = stored
        }
        if let stored = defaults.string(forKey: Constants.UserDefaultsKeys.customOpenEyeIconPath) {
            customOpenEyeIconPath = stored
        }
        if let stored = defaults.string(forKey: Constants.UserDefaultsKeys.customClosedEyeIconPath) {
            customClosedEyeIconPath = stored
        }

        // Posture Reminder
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.postureReminderEnabled) as? Bool {
            postureReminderEnabled = stored
        }
        if let colorData = defaults.data(forKey: Constants.UserDefaultsKeys.postureFadeColor),
           let color = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: colorData) {
            postureFadeColor = color
        }
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.postureSensitivity) as? Double {
            postureSensitivity = max(Constants.minPostureSensitivity, min(Constants.maxPostureSensitivity, stored))
        }
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.postureBaselineFaceHeight) as? Double {
            postureBaselineFaceHeight = stored
        }
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.postureBaselineFaceCenterY) as? Double {
            postureBaselineFaceCenterY = stored
        }

        // Break Reminder
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.breakReminderEnabled) as? Bool {
            breakReminderEnabled = stored
        }
        if let stored = defaults.object(forKey: "showBlinkStatistics") as? Bool {
            showBlinkStatistics = stored
        }
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.workInterval) as? Int {
            workInterval = stored
        }
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.customMinBreakDuration) as? Int {
            customMinBreakDuration = stored
        }
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.customMaxBreakDuration) as? Int {
            customMaxBreakDuration = stored
        }
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.breakDuration) as? Int {
            breakDuration = stored
        }
        if let stored = defaults.string(forKey: Constants.UserDefaultsKeys.breakReminderTitle) {
            breakReminderTitle = stored
        }
        if let stored = defaults.string(forKey: Constants.UserDefaultsKeys.breakReminderSubtitle) {
            breakReminderSubtitle = stored
        }
        if let stored = defaults.string(forKey: Constants.UserDefaultsKeys.breakReminderImagePath) {
            breakReminderImagePath = stored
        }
        if let stored = defaults.string(forKey: Constants.UserDefaultsKeys.timerStyle) {
            timerStyle = stored
        }

        // Color Temperature
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.colorTempEnabled) as? Bool {
            colorTempEnabled = stored
        }
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.colorTempAutoMode) as? Bool {
            colorTempAutoMode = stored
        }
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.manualTemperature) as? Int {
            manualTemperature = stored
        }
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.dayTemperature) as? Int {
            dayTemperature = stored
        }
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.nightTemperature) as? Int {
            nightTemperature = stored
        }
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.useAutoLocation) as? Bool {
            useAutoLocation = stored
        }
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.sunriseHour) as? Int {
            sunriseHour = stored
        }
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.sunriseMinute) as? Int {
            sunriseMinute = stored
        }
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.sunsetHour) as? Int {
            sunsetHour = stored
        }
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.sunsetMinute) as? Int {
            sunsetMinute = stored
        }
        if let stored = defaults.object(forKey: Constants.UserDefaultsKeys.transitionDuration) as? Int {
            transitionDuration = stored
        }
    }

    // MARK: - Setup Property Observers
    private func setupPropertyObservers() {
        // General
        $hasShownOnboarding
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.hasShownOnboarding)
            }
            .store(in: &cancellables)

        $launchAtLogin
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.launchAtLogin)
            }
            .store(in: &cancellables)

        // Blink Reminder
        $blinkReminderEnabled
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.blinkReminderEnabled)
            }
            .store(in: &cancellables)

        $blinkThreshold
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.blinkThreshold)
            }
            .store(in: &cancellables)

        $fadeSpeed
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.fadeSpeed)
            }
            .store(in: &cancellables)

        $fadeColor
            .dropFirst()
            .sink { [weak self] newColor in
                guard let self = self, !self.shouldSkipSaving else { return }
                do {
                    let colorData = try NSKeyedArchiver.archivedData(
                        withRootObject: newColor,
                        requiringSecureCoding: false
                    )
                    self.defaults.set(colorData, forKey: Constants.UserDefaultsKeys.fadeColor)
                } catch {
                    print("Failed to archive color: \(error)")
                }
            }
            .store(in: &cancellables)

        $fadeCoverage
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.fadeCoverage)
            }
            .store(in: &cancellables)

        $fadeOpacity
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.fadeOpacity)
            }
            .store(in: &cancellables)

        $earSensitivity
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.earSensitivity)
            }
            .store(in: &cancellables)

        $selectedCameraID
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.selectedCameraID)
            }
            .store(in: &cancellables)

        $blinkIconStyle
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.blinkIconStyle)
            }
            .store(in: &cancellables)

        $customOpenEyeIconPath
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.customOpenEyeIconPath)
            }
            .store(in: &cancellables)

        $customClosedEyeIconPath
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.customClosedEyeIconPath)
            }
            .store(in: &cancellables)

        // Posture Reminder
        $postureReminderEnabled
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.postureReminderEnabled)
            }
            .store(in: &cancellables)

        $postureFadeColor
            .dropFirst()
            .sink { [weak self] newColor in
                guard let self = self, !self.shouldSkipSaving else { return }
                do {
                    let colorData = try NSKeyedArchiver.archivedData(
                        withRootObject: newColor,
                        requiringSecureCoding: false
                    )
                    self.defaults.set(colorData, forKey: Constants.UserDefaultsKeys.postureFadeColor)
                } catch {
                    print("Failed to archive posture color: \(error)")
                }
            }
            .store(in: &cancellables)

        $postureSensitivity
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.postureSensitivity)
            }
            .store(in: &cancellables)

        $postureBaselineFaceHeight
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.postureBaselineFaceHeight)
            }
            .store(in: &cancellables)

        $postureBaselineFaceCenterY
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.postureBaselineFaceCenterY)
            }
            .store(in: &cancellables)

        // Break Reminder
        $breakReminderEnabled
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.breakReminderEnabled)
            }
            .store(in: &cancellables)

        $showBlinkStatistics
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: "showBlinkStatistics")
            }
            .store(in: &cancellables)

        $workInterval
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.workInterval)
            }
            .store(in: &cancellables)

        $customMinBreakDuration
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.customMinBreakDuration)
            }
            .store(in: &cancellables)

        $customMaxBreakDuration
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.customMaxBreakDuration)
            }
            .store(in: &cancellables)

        $breakDuration
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.breakDuration)
            }
            .store(in: &cancellables)

        $breakReminderTitle
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.breakReminderTitle)
            }
            .store(in: &cancellables)

        $breakReminderSubtitle
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.breakReminderSubtitle)
            }
            .store(in: &cancellables)

        $breakReminderImagePath
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.breakReminderImagePath)
            }
            .store(in: &cancellables)

        $timerStyle
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.timerStyle)
            }
            .store(in: &cancellables)

        // Color Temperature
        $colorTempEnabled
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.colorTempEnabled)
            }
            .store(in: &cancellables)

        $colorTempAutoMode
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.colorTempAutoMode)
            }
            .store(in: &cancellables)

        $manualTemperature
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.manualTemperature)
            }
            .store(in: &cancellables)

        $dayTemperature
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.dayTemperature)
            }
            .store(in: &cancellables)

        $nightTemperature
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.nightTemperature)
            }
            .store(in: &cancellables)

        $useAutoLocation
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.useAutoLocation)
            }
            .store(in: &cancellables)

        $sunriseHour
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.sunriseHour)
            }
            .store(in: &cancellables)

        $sunriseMinute
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.sunriseMinute)
            }
            .store(in: &cancellables)

        $sunsetHour
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.sunsetHour)
            }
            .store(in: &cancellables)

        $sunsetMinute
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.sunsetMinute)
            }
            .store(in: &cancellables)

        $transitionDuration
            .dropFirst()
            .sink { [weak self] newValue in
                self?.defaults.set(newValue, forKey: Constants.UserDefaultsKeys.transitionDuration)
            }
            .store(in: &cancellables)
    }

    // MARK: - Helper Methods
    func updatePreferenceWithoutSaving(_ preference: WritableKeyPath<PreferencesService, NSColor>, to value: NSColor) {
        withoutSavingTrigger {
            if preference == \PreferencesService.fadeColor {
                self.fadeColor = value
            }
        }
    }

    private func withoutSavingTrigger(_ action: () -> Void) {
        shouldSkipSaving = true
        action()
        shouldSkipSaving = false
    }

    // MARK: - Computed Properties for Time
    var sunriseTime: Date {
        var components = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        components.hour = sunriseHour
        components.minute = sunriseMinute
        return Calendar.current.date(from: components) ?? Date()
    }

    var sunsetTime: Date {
        var components = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        components.hour = sunsetHour
        components.minute = sunsetMinute
        return Calendar.current.date(from: components) ?? Date()
    }
}
