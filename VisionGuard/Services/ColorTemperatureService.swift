//
//  ColorTemperatureService.swift
//  VisionGuard
//
//  护眼卫士 - 色温调节服务
//
//  科学依据：
//  1. 蓝光（450-495nm波长）会抑制褪黑素分泌，影响昼夜节律
//     参考: "Evening use of light-emitting eReaders negatively affects sleep" (PNAS, 2014)
//
//  2. 色温与蓝光含量关系：
//     - 6500K (D65): 标准日光白点，蓝光含量100%
//     - 5000K: 中性光，蓝光减少约15%
//     - 4000K: 暖白光，蓝光减少约35%
//     - 3000K: 暖光，蓝光减少约50%
//     - 2700K: 白炽灯色温，蓝光减少约60%
//     - 1900K: 烛光，蓝光含量最低
//
//  3. 建议使用模式（参考f.lux）：
//     - 日间: 6500K（保持警觉）
//     - 日落过渡: 60分钟内逐渐降低
//     - 夜间: 3400K（卤素灯级别）
//     - 深夜: 2700K或更低（白炽灯级别）
//     - 睡前2小时: 建议2700K以下
//
//  使用方法:
//  1. 启用服务: ColorTemperatureService.shared.start()
//  2. 停用服务: ColorTemperatureService.shared.stop()
//  3. 手动设置色温: ColorTemperatureService.shared.setTemperature(4000)
//  4. 自定义gamma: ColorTemperatureService.shared.setCustomGamma(red:green:blue:)
//

import Foundation
import Combine
import AppKit
import CoreGraphics
import CoreLocation

// MARK: - Gamma Profile Model

/// Gamma配置文件，用于自定义显示器色彩校准
struct GammaProfile: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    var redMin: Float
    var redMax: Float
    var redGamma: Float
    var greenMin: Float
    var greenMax: Float
    var greenGamma: Float
    var blueMin: Float
    var blueMax: Float
    var blueGamma: Float

    init(
        id: UUID = UUID(),
        name: String,
        redMin: Float = 0, redMax: Float = 1, redGamma: Float = 1,
        greenMin: Float = 0, greenMax: Float = 1, greenGamma: Float = 1,
        blueMin: Float = 0, blueMax: Float = 1, blueGamma: Float = 1
    ) {
        self.id = id
        self.name = name
        self.redMin = redMin
        self.redMax = redMax
        self.redGamma = redGamma
        self.greenMin = greenMin
        self.greenMax = greenMax
        self.greenGamma = greenGamma
        self.blueMin = blueMin
        self.blueMax = blueMax
        self.blueGamma = blueGamma
    }

    /// 预设配置：正常（无调整）
    static let normal = GammaProfile(name: "正常")

    /// 预设配置：护眼模式（对应4500K色温）
    /// 通过 kelvinToRGB(4500) 计算得到
    static let eyeCare = GammaProfile(
        name: "护眼模式",
        redMax: 1.0, redGamma: 1.0,
        greenMax: 0.855, greenGamma: 1.0,
        blueMax: 0.74, blueGamma: 1.0
    )

    /// 预设配置：夜间模式（对应3200K色温）
    /// 通过 kelvinToRGB(3200) 计算得到，与 ColorTemperaturePreset.night 一致
    static let night = GammaProfile(
        name: "夜间模式",
        redMax: 1.0, redGamma: 1.0,
        greenMax: 0.72, greenGamma: 1.0,
        blueMax: 0.48, blueGamma: 1.0
    )

    /// 预设配置：深夜模式（对应2700K色温）
    /// 通过 kelvinToRGB(2700) 计算得到，与 ColorTemperaturePreset.lateNight 一致
    static let lateNight = GammaProfile(
        name: "深夜模式",
        redMax: 1.0, redGamma: 1.0,
        greenMax: 0.655, greenGamma: 1.0,
        blueMax: 0.34, blueGamma: 1.0
    )
}

// MARK: - Color Temperature Preset

/// 色温预设配置，基于科学研究
enum ColorTemperaturePreset: String, CaseIterable, Identifiable {
    case daylight = "日光模式"
    case working = "工作模式"
    case relaxed = "放松模式"
    case evening = "傍晚模式"
    case night = "夜间模式"
    case lateNight = "深夜模式"
    case custom = "自定义"

    var id: String { rawValue }

    /// 对应的色温（开尔文）
    var temperature: Int {
        switch self {
        case .daylight: return 6500   // 标准日光，保持警觉
        case .working: return 5500    // 中性白，适合长时间工作
        case .relaxed: return 4500    // 轻微暖色，减少眼疲劳
        case .evening: return 3800    // 傍晚模式，开始减少蓝光
        case .night: return 3200      // 夜间模式，显著减少蓝光
        case .lateNight: return 2700  // 深夜模式，最小化蓝光
        case .custom: return 4000
        }
    }

    /// 科学说明
    var description: String {
        switch self {
        case .daylight:
            return "6500K - 标准日光白点(D65)，蓝光含量100%，适合需要保持警觉的白天工作"
        case .working:
            return "5500K - 中性白光，蓝光减少约15%，适合长时间屏幕工作"
        case .relaxed:
            return "4500K - 暖白光，蓝光减少约30%，适合休闲阅读"
        case .evening:
            return "3800K - 傍晚色温，蓝光减少约40%，建议日落后使用"
        case .night:
            return "3200K - 夜间色温，蓝光减少约50%，适合睡前2-3小时"
        case .lateNight:
            return "2700K - 白炽灯色温，蓝光减少约60%，适合睡前1小时内"
        case .custom:
            return "自定义色温和gamma曲线"
        }
    }
}

// MARK: - Color Temperature Service

class ColorTemperatureService: NSObject, ObservableObject {
    static let shared = ColorTemperatureService()

    // MARK: - Published Properties
    @Published var isEnabled: Bool = false
    @Published var currentTemperature: Int = 6500
    @Published var currentPreset: ColorTemperaturePreset = .daylight
    @Published var isTransitioning: Bool = false
    @Published var customProfiles: [GammaProfile] = []
    @Published var activeProfile: GammaProfile?

    // Location related
    @Published var currentLocation: CLLocation?
    @Published var calculatedSunrise: Date?
    @Published var calculatedSunset: Date?

    // MARK: - Private Properties
    private var preferencesService = PreferencesService.shared
    private var cancellables = Set<AnyCancellable>()
    private var updateTimer: Timer?
    private var transitionTimer: Timer?
    private var locationManager: CLLocationManager?

    // Transition state
    private var transitionStartTemperature: Int = 6500
    private var transitionEndTemperature: Int = 6500
    private var transitionProgress: Double = 0
    private var transitionDuration: TimeInterval = 0

    // Original gamma values for restoration
    private var originalGammaStored: Bool = false

    // MARK: - Initialization
    private override init() {
        super.init()
        loadCustomProfiles()
        setupPreferenceObservers()
        setupLocationManager()
    }

    deinit {
        stop()
        cancellables.removeAll()
    }

    // MARK: - Setup

    private func setupPreferenceObservers() {
        preferencesService.$colorTempEnabled
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] enabled in
                if enabled {
                    self?.start()
                } else {
                    self?.stop()
                }
            }
            .store(in: &cancellables)

        // Monitor auto/manual mode changes
        preferencesService.$colorTempAutoMode
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isAutoMode in
                guard let self = self else { return }

                // 切换模式时，取消正在进行的过渡动画
                self.cancelTransition()

                if isAutoMode {
                    // 切换到自动模式
                    self.updateTemperatureIfNeeded()
                } else {
                    // 切换到手动模式，立即应用手动色温
                    let manualTemp = self.preferencesService.manualTemperature
                    self.currentTemperature = manualTemp
                    self.applyTemperature(manualTemp)
                }
            }
            .store(in: &cancellables)

        // Monitor manual temperature changes
        preferencesService.$manualTemperature
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newTemp in
                guard let self = self else { return }
                if self.isEnabled && !self.preferencesService.colorTempAutoMode {
                    // 手动模式下即时应用
                    self.setTemperature(newTemp, animated: false)
                }
            }
            .store(in: &cancellables)

        // Monitor preference changes (for auto mode)
        Publishers.CombineLatest4(
            preferencesService.$dayTemperature,
            preferencesService.$nightTemperature,
            preferencesService.$transitionDuration,
            preferencesService.$useAutoLocation
        )
        .dropFirst()
        .receive(on: DispatchQueue.main)
        .sink { [weak self] _, _, _, _ in
            guard let self = self else { return }
            if self.preferencesService.colorTempAutoMode {
                self.updateTemperatureIfNeeded()
            }
        }
        .store(in: &cancellables)

        // Monitor manual time changes
        Publishers.CombineLatest4(
            preferencesService.$sunriseHour,
            preferencesService.$sunriseMinute,
            preferencesService.$sunsetHour,
            preferencesService.$sunsetMinute
        )
        .dropFirst()
        .receive(on: DispatchQueue.main)
        .sink { [weak self] _, _, _, _ in
            guard let self = self else { return }
            if self.preferencesService.colorTempAutoMode && !self.preferencesService.useAutoLocation {
                self.updateTemperatureIfNeeded()
            }
        }
        .store(in: &cancellables)
    }

    private func setupLocationManager() {
        locationManager = CLLocationManager()
        locationManager?.delegate = self
        locationManager?.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    // MARK: - Public Methods

    /// 启动色温调节服务
    func start() {
        guard !isEnabled else { return }
        isEnabled = true

        // Request location if auto mode
        if preferencesService.useAutoLocation {
            requestLocation()
        }

        // Start periodic updates
        updateTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.updateTemperatureIfNeeded()
        }
        // 允许系统合并定时器唤醒，降低功耗
        updateTimer?.tolerance = 10

        // Initial update
        updateTemperatureIfNeeded()

        print("Color temperature service started")
    }

    /// 停止色温调节服务并恢复原始显示设置
    func stop() {
        guard isEnabled else { return }
        isEnabled = false

        updateTimer?.invalidate()
        updateTimer = nil
        transitionTimer?.invalidate()
        transitionTimer = nil

        // Restore original gamma
        resetToDefaultGamma()

        print("Color temperature service stopped")
    }

    /// 手动设置色温（开尔文）
    func setTemperature(_ kelvin: Int, animated: Bool = true) {
        let clampedTemp = max(Constants.minTemperature, min(Constants.maxTemperature, kelvin))

        if animated && isEnabled {
            startTransition(to: clampedTemp, duration: 1.0)
        } else {
            currentTemperature = clampedTemp
            applyTemperature(clampedTemp)
        }

        // Update preset if matches
        currentPreset = ColorTemperaturePreset.allCases.first { $0.temperature == clampedTemp } ?? .custom
    }

    /// 应用预设配置
    func applyPreset(_ preset: ColorTemperaturePreset) {
        currentPreset = preset
        if preset != .custom {
            setTemperature(preset.temperature)
        }
    }

    /// 设置自定义Gamma值
    /// - Parameters:
    ///   - red: 红色通道gamma值 (0.1 - 3.0)
    ///   - green: 绿色通道gamma值 (0.1 - 3.0)
    ///   - blue: 蓝色通道gamma值 (0.1 - 3.0)
    func setCustomGamma(red: Float, green: Float, blue: Float) {
        let profile = GammaProfile(
            name: "自定义",
            redGamma: red,
            greenGamma: green,
            blueGamma: blue
        )
        applyGammaProfile(profile)
    }

    /// 设置自定义Gamma配置（完整控制）
    func setCustomGammaFull(
        redMin: Float, redMax: Float, redGamma: Float,
        greenMin: Float, greenMax: Float, greenGamma: Float,
        blueMin: Float, blueMax: Float, blueGamma: Float
    ) {
        let profile = GammaProfile(
            name: "自定义",
            redMin: redMin, redMax: redMax, redGamma: redGamma,
            greenMin: greenMin, greenMax: greenMax, greenGamma: greenGamma,
            blueMin: blueMin, blueMax: blueMax, blueGamma: blueGamma
        )
        applyGammaProfile(profile)
    }

    /// 应用Gamma配置文件
    func applyGammaProfile(_ profile: GammaProfile) {
        activeProfile = profile

        for display in getActiveDisplays() {
            CGSetDisplayTransferByFormula(
                display,
                CGGammaValue(profile.redMin), CGGammaValue(profile.redMax), CGGammaValue(profile.redGamma),
                CGGammaValue(profile.greenMin), CGGammaValue(profile.greenMax), CGGammaValue(profile.greenGamma),
                CGGammaValue(profile.blueMin), CGGammaValue(profile.blueMax), CGGammaValue(profile.blueGamma)
            )
        }
    }

    /// 保存自定义配置
    func saveCustomProfile(_ profile: GammaProfile) {
        if let index = customProfiles.firstIndex(where: { $0.id == profile.id }) {
            customProfiles[index] = profile
        } else {
            customProfiles.append(profile)
        }
        saveCustomProfiles()
    }

    /// 删除自定义配置
    func deleteCustomProfile(_ profile: GammaProfile) {
        customProfiles.removeAll { $0.id == profile.id }
        saveCustomProfiles()
    }

    /// 请求位置权限并获取位置
    func requestLocation() {
        locationManager?.requestWhenInUseAuthorization()
        locationManager?.requestLocation()
    }

    /// 恢复默认显示设置
    func resetToDefaultGamma() {
        CGDisplayRestoreColorSyncSettings()
        activeProfile = nil
        currentTemperature = 6500
        print("Gamma restored to default")
    }

    /// 取消正在进行的过渡动画
    func cancelTransition() {
        transitionTimer?.invalidate()
        transitionTimer = nil
        isTransitioning = false
        transitionProgress = 0
        print("Transition cancelled")
    }

    // MARK: - Private Methods

    private func updateTemperatureIfNeeded() {
        guard isEnabled else { return }

        if preferencesService.colorTempAutoMode {
            // 自动模式：根据时间计算目标色温
            let targetTemperature = calculateTargetTemperature()

            if targetTemperature != currentTemperature {
                let transitionMinutes = preferencesService.transitionDuration
                startTransition(to: targetTemperature, duration: TimeInterval(transitionMinutes * 60))
            }
        } else {
            // 手动模式：直接应用用户设置的色温
            let targetTemperature = preferencesService.manualTemperature
            if targetTemperature != currentTemperature {
                setTemperature(targetTemperature, animated: false)
            }
        }
    }

    /// 根据当前时间计算目标色温
    ///
    /// 算法说明（简化版）：
    /// 1. 日出到日落：维持 6500K 日间色温
    /// 2. 日落开始：从 6500K 过渡到 2700K（过渡时长可自定义，默认2小时）
    /// 3. 过渡完成后到次日日出：维持 2700K 夜间色温
    /// 4. 日出时：立即切换到 6500K（日出过渡较快）
    private func calculateTargetTemperature() -> Int {
        let now = Date()
        let calendar = Calendar.current

        // Get sunrise and sunset times
        let sunrise: Date
        let sunset: Date

        if preferencesService.useAutoLocation, let calcSunrise = calculatedSunrise, let calcSunset = calculatedSunset {
            sunrise = calcSunrise
            sunset = calcSunset
        } else {
            sunrise = preferencesService.sunriseTime
            sunset = preferencesService.sunsetTime
        }

        // 使用用户偏好设置的日间/夜间色温
        let dayTemp = preferencesService.dayTemperature
        let nightTemp = preferencesService.nightTemperature

        // Calculate transition period after sunset
        let transitionMinutes = preferencesService.transitionDuration
        let sunsetTransitionEnd = calendar.date(byAdding: .minute, value: transitionMinutes, to: sunset) ?? sunset

        // 日出过渡较快（30分钟）
        let sunriseTransitionEnd = calendar.date(byAdding: .minute, value: 30, to: sunrise) ?? sunrise

        // Determine which period we're in
        if now < sunrise {
            // Before sunrise - night temperature (2700K)
            return nightTemp
        } else if now < sunriseTransitionEnd {
            // Sunrise transition - quickly increase to day temperature
            let progress = now.timeIntervalSince(sunrise) / sunriseTransitionEnd.timeIntervalSince(sunrise)
            return interpolateTemperature(from: nightTemp, to: dayTemp, progress: progress)
        } else if now < sunset {
            // Daytime (sunrise to sunset) - day temperature (6500K)
            return dayTemp
        } else if now < sunsetTransitionEnd {
            // Sunset transition - gradually decrease to night temperature
            let progress = now.timeIntervalSince(sunset) / sunsetTransitionEnd.timeIntervalSince(sunset)
            return interpolateTemperature(from: dayTemp, to: nightTemp, progress: progress)
        } else {
            // After sunset transition complete - night temperature (2700K)
            return nightTemp
        }
    }

    private func interpolateTemperature(from start: Int, to end: Int, progress: Double) -> Int {
        let clampedProgress = max(0, min(1, progress))
        // Use smooth easing for more natural transition
        let easedProgress = smoothstep(clampedProgress)
        return start + Int(Double(end - start) * easedProgress)
    }

    /// Smoothstep函数，提供平滑的过渡曲线
    private func smoothstep(_ x: Double) -> Double {
        return x * x * (3 - 2 * x)
    }

    private func startTransition(to targetTemperature: Int, duration: TimeInterval) {
        transitionTimer?.invalidate()

        transitionStartTemperature = currentTemperature
        transitionEndTemperature = targetTemperature
        transitionProgress = 0
        transitionDuration = max(duration, 0.1)
        isTransitioning = true

        // 自适应更新间隔：整个过渡最多 ~120 步。默认 2 小时的日落过渡
        // 之前每秒设置一次 gamma（7200 次），实际上每步色温只变 ~0.5K，
        // 完全是浪费；120 步意味着每步 ~30K，视觉上仍无感知。
        let updateInterval: TimeInterval = max(1.0, transitionDuration / 120.0)
        let steps = Int(transitionDuration / updateInterval)

        if steps <= 1 {
            // Instant transition
            currentTemperature = targetTemperature
            applyTemperature(targetTemperature)
            isTransitioning = false
            return
        }

        transitionTimer = Timer.scheduledTimer(withTimeInterval: updateInterval, repeats: true) { [weak self] timer in
            guard let self = self else {
                timer.invalidate()
                return
            }

            self.transitionProgress += updateInterval / self.transitionDuration

            if self.transitionProgress >= 1.0 {
                self.currentTemperature = self.transitionEndTemperature
                self.applyTemperature(self.transitionEndTemperature)
                self.isTransitioning = false
                timer.invalidate()
            } else {
                let newTemp = self.interpolateTemperature(
                    from: self.transitionStartTemperature,
                    to: self.transitionEndTemperature,
                    progress: self.transitionProgress
                )
                // 色温值没变时跳过 gamma 设置，避免无意义的显示管线调用
                if newTemp != self.currentTemperature {
                    self.currentTemperature = newTemp
                    self.applyTemperature(newTemp)
                }
            }
        }
        transitionTimer?.tolerance = updateInterval * 0.2
    }

    private func applyTemperature(_ kelvin: Int) {
        let rgb = kelvinToRGB(kelvin)

        for display in getActiveDisplays() {
            CGSetDisplayTransferByFormula(
                display,
                0, CGGammaValue(rgb.red), 1.0,    // Red: min, max, gamma
                0, CGGammaValue(rgb.green), 1.0,  // Green: min, max, gamma
                0, CGGammaValue(rgb.blue), 1.0    // Blue: min, max, gamma
            )
        }
    }

    /// 色温（开尔文）转RGB系数
    ///
    /// 基于普朗克黑体辐射定律和CIE色度学
    /// 算法参考: Tanner Helland's color temperature algorithm
    ///
    /// 科学依据:
    /// - 较低色温(2700K): R=1.0, G≈0.82, B≈0.53 (暖色，低蓝光)
    /// - 中等色温(4000K): R=1.0, G≈0.93, B≈0.76 (中性偏暖)
    /// - 标准色温(6500K): R=1.0, G=1.0, B=1.0 (日光白点)
    private func kelvinToRGB(_ kelvin: Int) -> (red: Float, green: Float, blue: Float) {
        let temp = Double(kelvin) / 100.0
        var red: Double
        var green: Double
        var blue: Double

        // Calculate Red
        if temp <= 66 {
            red = 255
        } else {
            red = 329.698727446 * pow(temp - 60, -0.1332047592)
            red = max(0, min(255, red))
        }

        // Calculate Green
        if temp <= 66 {
            green = 99.4708025861 * log(temp) - 161.1195681661
        } else {
            green = 288.1221695283 * pow(temp - 60, -0.0755148492)
        }
        green = max(0, min(255, green))

        // Calculate Blue
        if temp >= 66 {
            blue = 255
        } else if temp <= 19 {
            blue = 0
        } else {
            blue = 138.5177312231 * log(temp - 10) - 305.0447927307
            blue = max(0, min(255, blue))
        }

        // Normalize to 0-1 range
        return (
            red: Float(red / 255.0),
            green: Float(green / 255.0),
            blue: Float(blue / 255.0)
        )
    }

    private func getActiveDisplays() -> [CGDirectDisplayID] {
        var displayCount: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &displayCount)

        var displays = [CGDirectDisplayID](repeating: 0, count: Int(displayCount))
        CGGetActiveDisplayList(displayCount, &displays, &displayCount)

        return displays
    }

    // MARK: - Custom Profile Persistence

    private func loadCustomProfiles() {
        guard let data = UserDefaults.standard.data(forKey: "customGammaProfiles"),
              let profiles = try? JSONDecoder().decode([GammaProfile].self, from: data) else {
            return
        }
        customProfiles = profiles
    }

    private func saveCustomProfiles() {
        guard let data = try? JSONEncoder().encode(customProfiles) else { return }
        UserDefaults.standard.set(data, forKey: "customGammaProfiles")
    }
}

// MARK: - CLLocationManagerDelegate

extension ColorTemperatureService: CLLocationManagerDelegate {
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        currentLocation = location

        // Calculate sunrise/sunset for this location
        let sunTimes = SunCalculator.calculateSunriseSunset(
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude,
            date: Date()
        )

        calculatedSunrise = sunTimes.sunrise
        calculatedSunset = sunTimes.sunset

        // Update preferences for display
        if let sunrise = sunTimes.sunrise {
            let components = Calendar.current.dateComponents([.hour, .minute], from: sunrise)
            preferencesService.sunriseHour = components.hour ?? 6
            preferencesService.sunriseMinute = components.minute ?? 30
        }

        if let sunset = sunTimes.sunset {
            let components = Calendar.current.dateComponents([.hour, .minute], from: sunset)
            preferencesService.sunsetHour = components.hour ?? 18
            preferencesService.sunsetMinute = components.minute ?? 30
        }

        // Update temperature based on new times
        updateTemperatureIfNeeded()

        print("Location updated: \(location.coordinate.latitude), \(location.coordinate.longitude)")
        print("Calculated sunrise: \(String(describing: calculatedSunrise)), sunset: \(String(describing: calculatedSunset))")
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("Location error: \(error.localizedDescription)")
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            manager.requestLocation()
        case .denied, .restricted:
            print("Location access denied")
        case .notDetermined:
            break
        @unknown default:
            break
        }
    }
}
