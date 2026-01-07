//
//  StatusBarController.swift
//  VisionGuard
//
//  护眼卫士 - macOS护眼应用
//

import Foundation
import AppKit
import SwiftUI
import Combine

// MARK: - Custom Slider View for Menu

class MenuSliderView: NSView {
    private let stackView = NSStackView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let slider = NSSlider()
    private let valueLabel = NSTextField(labelWithString: "")

    var value: Double {
        get { return slider.doubleValue }
        set {
            slider.doubleValue = newValue
            updateValueLabel()
        }
    }

    var onValueChanged: ((Double) -> Void)?
    private var customTextValues: [String]?
    private var unitText: String
    private var isDiscrete: Bool
    private var numberOfTickMarks: Int
    private var allowsMiddleValues: Bool

    init(title: String, minValue: Double, maxValue: Double, initialValue: Double, unitText: String = "s",
         isDiscrete: Bool = false, numberOfTickMarks: Int = 0, allowsMiddleValues: Bool = true, customTextValues: [String]? = nil) {
        self.customTextValues = customTextValues
        self.unitText = unitText
        self.isDiscrete = isDiscrete
        self.numberOfTickMarks = numberOfTickMarks
        self.allowsMiddleValues = allowsMiddleValues

        super.init(frame: .zero)

        // Configure title label
        titleLabel.stringValue = "\(title):"
        titleLabel.font = NSFont.systemFont(ofSize: 13)
        titleLabel.textColor = .labelColor
        titleLabel.isEditable = false
        titleLabel.isSelectable = false
        titleLabel.isBordered = false
        titleLabel.backgroundColor = .clear

        // Configure value label
        valueLabel.font = NSFont.systemFont(ofSize: 13)
        valueLabel.textColor = .secondaryLabelColor
        valueLabel.isEditable = false
        valueLabel.isSelectable = false
        valueLabel.isBordered = false
        valueLabel.backgroundColor = .clear
        valueLabel.alignment = .right
        valueLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)

        // Configure slider
        slider.minValue = minValue
        slider.maxValue = maxValue
        slider.doubleValue = initialValue
        slider.target = self
        slider.action = #selector(sliderChanged(_:))

        if isDiscrete && numberOfTickMarks > 0 {
            slider.numberOfTickMarks = numberOfTickMarks
            slider.allowsTickMarkValuesOnly = !allowsMiddleValues
            slider.tickMarkPosition = .below
        }

        // Set up header row
        let headerStack = NSStackView(views: [titleLabel, valueLabel])
        headerStack.distribution = .fill
        headerStack.spacing = 8

        // Set up main stack
        stackView.orientation = .vertical
        stackView.alignment = .leading
        stackView.distribution = .fill
        stackView.spacing = 4
        stackView.addArrangedSubview(headerStack)
        stackView.addArrangedSubview(slider)

        slider.widthAnchor.constraint(equalTo: stackView.widthAnchor).isActive = true
        headerStack.widthAnchor.constraint(equalTo: stackView.widthAnchor).isActive = true

        addSubview(stackView)
        stackView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            stackView.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            stackView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10)
        ])

        updateValueLabel()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func sliderChanged(_ sender: NSSlider) {
        if isDiscrete && !slider.allowsTickMarkValuesOnly && numberOfTickMarks > 1 {
            let range = slider.maxValue - slider.minValue
            let stepSize = range / Double(numberOfTickMarks - 1)
            let steps = round((sender.doubleValue - slider.minValue) / stepSize)
            let snappedValue = slider.minValue + (steps * stepSize)

            if abs(sender.doubleValue - snappedValue) > 0.01 {
                sender.doubleValue = snappedValue
            }
        }

        updateValueLabel()
        onValueChanged?(sender.doubleValue)
    }

    private func updateValueLabel() {
        if let customTextValues = customTextValues, customTextValues.count >= 3 {
            let normalizedValue = (slider.doubleValue - slider.minValue) / (slider.maxValue - slider.minValue)

            if normalizedValue >= 0.66 {
                valueLabel.stringValue = customTextValues[2]
            } else if normalizedValue >= 0.33 {
                valueLabel.stringValue = customTextValues[1]
            } else {
                valueLabel.stringValue = customTextValues[0]
            }
        } else if isDiscrete && unitText == "s" {
            valueLabel.stringValue = "\(Int(round(slider.doubleValue)))\(unitText)"
        } else if unitText == "min" {
            valueLabel.stringValue = "\(Int(slider.doubleValue))\(unitText)"
        } else if unitText == "K" {
            valueLabel.stringValue = "\(Int(slider.doubleValue))\(unitText)"
        } else {
            valueLabel.stringValue = "\(Int(slider.doubleValue))\(unitText)"
        }
    }
}

// MARK: - StatusBarController

class StatusBarController {
    private var statusItem: NSStatusItem
    private var menu: NSMenu
    private var preferencesService = PreferencesService.shared
    private var fadeService = FadeService.shared
    private var breakReminderService = BreakReminderService.shared
    private var colorTemperatureService = ColorTemperatureService.shared
    private var eyeTrackingService: EyeTrackingService?

    private var blinkThresholdView: MenuSliderView?
    private var fadeSpeedView: MenuSliderView?
    private var earSensitivityView: MenuSliderView?
    private var workIntervalView: MenuSliderView?
    private var breakDurationView: MenuSliderView?
    private var dayTempView: MenuSliderView?
    private var nightTempView: MenuSliderView?
    private var currentTempLabel: NSMenuItem?

    private var cancelBag = Set<AnyCancellable>()
    private var eyeTrackingCancelBag = Set<AnyCancellable>()

    // Icons for menu bar
    private let closedEyeImage: NSImage = {
        let image = NSImage(systemSymbolName: "eye.slash", accessibilityDescription: "Eye Closed") ?? NSImage()
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = true
        return image
    }()

    private let openEyeImage: NSImage = {
        let image = NSImage(systemSymbolName: "eye", accessibilityDescription: "Eye Open") ?? NSImage()
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = true
        return image
    }()

    // Work item for delayed fade action
    private var fadeDelayWorkItem: DispatchWorkItem?

    init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem.button {
            button.image = closedEyeImage
        }

        menu = NSMenu()
        menu.autoenablesItems = false

        buildMenu()

        statusItem.menu = menu

        setupPreferenceObservers()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        cancelBag.removeAll()
        eyeTrackingCancelBag.removeAll()
    }

    // MARK: - Menu Building

    private func buildMenu() {
        // Section: Blink Reminder (眨眼提醒)
        menu.addItem(createSectionHeader("眨眼提醒"))

        let blinkReminderItem = NSMenuItem(title: "启用眨眼提醒", action: #selector(toggleBlinkReminder(_:)), keyEquivalent: "")
        blinkReminderItem.state = preferencesService.blinkReminderEnabled ? .on : .off
        blinkReminderItem.target = self
        menu.addItem(blinkReminderItem)

        // Blink Threshold slider
        let blinkThresholdItem = NSMenuItem()
        let blinkThresholdView = MenuSliderView(
            title: "眨眼间隔",
            minValue: Constants.minBlinkThreshold,
            maxValue: Constants.maxBlinkThreshold,
            initialValue: preferencesService.blinkThreshold,
            unitText: "s",
            isDiscrete: true,
            numberOfTickMarks: 10,
            allowsMiddleValues: false
        )
        blinkThresholdView.onValueChanged = { [weak self] newValue in
            self?.preferencesService.blinkThreshold = newValue
        }
        blinkThresholdView.frame = NSRect(x: 0, y: 0, width: 280, height: 70)
        blinkThresholdItem.view = blinkThresholdView
        menu.addItem(blinkThresholdItem)
        self.blinkThresholdView = blinkThresholdView

        // Fade Speed slider
        let fadeSpeedItem = NSMenuItem()
        let fadeSpeedView = MenuSliderView(
            title: "渐变时间",
            minValue: Constants.minFadeSpeed,
            maxValue: Constants.maxFadeSpeed,
            initialValue: preferencesService.fadeSpeed,
            unitText: "s",
            isDiscrete: true,
            numberOfTickMarks: 5,
            allowsMiddleValues: false
        )
        fadeSpeedView.onValueChanged = { [weak self] newValue in
            self?.preferencesService.fadeSpeed = newValue
        }
        fadeSpeedView.frame = NSRect(x: 0, y: 0, width: 280, height: 70)
        fadeSpeedItem.view = fadeSpeedView
        menu.addItem(fadeSpeedItem)
        self.fadeSpeedView = fadeSpeedView

        // EAR Sensitivity slider
        let earSensitivityItem = NSMenuItem()
        let earSensitivityView = MenuSliderView(
            title: "眨眼灵敏度",
            minValue: Constants.minEARSensitivity,
            maxValue: Constants.maxEARSensitivity,
            initialValue: preferencesService.earSensitivity,
            unitText: "",
            isDiscrete: true,
            numberOfTickMarks: 3,
            allowsMiddleValues: false,
            customTextValues: ["低", "中", "高"]
        )
        earSensitivityView.onValueChanged = { [weak self] newValue in
            self?.preferencesService.earSensitivity = newValue
        }
        earSensitivityView.frame = NSRect(x: 0, y: 0, width: 280, height: 70)
        earSensitivityItem.view = earSensitivityView
        menu.addItem(earSensitivityItem)
        self.earSensitivityView = earSensitivityView

        // Fade Color submenu
        addColorSubmenu()

        // Camera Selection submenu
        addCameraSubmenu()

        menu.addItem(NSMenuItem.separator())

        // Section: Break Reminder (休息提醒)
        menu.addItem(createSectionHeader("休息提醒"))

        let breakReminderItem = NSMenuItem(title: "启用休息提醒", action: #selector(toggleBreakReminder(_:)), keyEquivalent: "")
        breakReminderItem.state = preferencesService.breakReminderEnabled ? .on : .off
        breakReminderItem.target = self
        menu.addItem(breakReminderItem)

        // Work Interval slider
        let workIntervalItem = NSMenuItem()
        let workIntervalView = MenuSliderView(
            title: "工作间隔",
            minValue: Double(Constants.minWorkInterval),
            maxValue: Double(Constants.maxWorkInterval),
            initialValue: Double(preferencesService.workInterval),
            unitText: "min",
            isDiscrete: true,
            numberOfTickMarks: (Constants.maxWorkInterval - Constants.minWorkInterval) / 5 + 1,
            allowsMiddleValues: false
        )
        workIntervalView.onValueChanged = { [weak self] newValue in
            self?.preferencesService.workInterval = Int(newValue)
        }
        workIntervalView.frame = NSRect(x: 0, y: 0, width: 280, height: 70)
        workIntervalItem.view = workIntervalView
        menu.addItem(workIntervalItem)
        self.workIntervalView = workIntervalView

        // Break Duration slider
        let breakDurationItem = NSMenuItem()
        let breakDurationView = MenuSliderView(
            title: "休息时间",
            minValue: Double(Constants.minBreakDuration),
            maxValue: Double(Constants.maxBreakDuration),
            initialValue: Double(preferencesService.breakDuration),
            unitText: "s",
            isDiscrete: true,
            numberOfTickMarks: (Constants.maxBreakDuration - Constants.minBreakDuration) / 5 + 1,
            allowsMiddleValues: false
        )
        breakDurationView.onValueChanged = { [weak self] newValue in
            self?.preferencesService.breakDuration = Int(newValue)
        }
        breakDurationView.frame = NSRect(x: 0, y: 0, width: 280, height: 70)
        breakDurationItem.view = breakDurationView
        menu.addItem(breakDurationItem)
        self.breakDurationView = breakDurationView

        menu.addItem(NSMenuItem.separator())

        // Section: Color Temperature (色温调节)
        menu.addItem(createSectionHeader("护眼色温"))

        let colorTempItem = NSMenuItem(title: "启用护眼色温", action: #selector(toggleColorTemperature(_:)), keyEquivalent: "")
        colorTempItem.state = preferencesService.colorTempEnabled ? .on : .off
        colorTempItem.target = self
        menu.addItem(colorTempItem)

        // Current temperature display
        let currentTempLabel = NSMenuItem(title: "当前色温: 6500K", action: nil, keyEquivalent: "")
        currentTempLabel.isEnabled = false
        menu.addItem(currentTempLabel)
        self.currentTempLabel = currentTempLabel

        // Day Temperature slider
        let dayTempItem = NSMenuItem()
        let dayTempView = MenuSliderView(
            title: "日间色温",
            minValue: Double(Constants.minTemperature),
            maxValue: Double(Constants.maxTemperature),
            initialValue: Double(preferencesService.dayTemperature),
            unitText: "K",
            isDiscrete: true,
            numberOfTickMarks: 8,
            allowsMiddleValues: false
        )
        dayTempView.onValueChanged = { [weak self] newValue in
            self?.preferencesService.dayTemperature = Int(newValue)
        }
        dayTempView.frame = NSRect(x: 0, y: 0, width: 280, height: 70)
        dayTempItem.view = dayTempView
        menu.addItem(dayTempItem)
        self.dayTempView = dayTempView

        // Night Temperature slider
        let nightTempItem = NSMenuItem()
        let nightTempView = MenuSliderView(
            title: "夜间色温",
            minValue: Double(Constants.minTemperature),
            maxValue: Double(Constants.maxTemperature),
            initialValue: Double(preferencesService.nightTemperature),
            unitText: "K",
            isDiscrete: true,
            numberOfTickMarks: 8,
            allowsMiddleValues: false
        )
        nightTempView.onValueChanged = { [weak self] newValue in
            self?.preferencesService.nightTemperature = Int(newValue)
        }
        nightTempView.frame = NSRect(x: 0, y: 0, width: 280, height: 70)
        nightTempItem.view = nightTempView
        menu.addItem(nightTempItem)
        self.nightTempView = nightTempView

        // Preset submenu
        addColorTempPresetSubmenu()

        // Auto location toggle
        let autoLocationItem = NSMenuItem(title: "自动获取日出日落时间", action: #selector(toggleAutoLocation(_:)), keyEquivalent: "")
        autoLocationItem.state = preferencesService.useAutoLocation ? .on : .off
        autoLocationItem.target = self
        menu.addItem(autoLocationItem)

        // Manual time settings submenu
        addSunTimeSubmenu()

        // Gamma settings submenu
        addGammaSettingsSubmenu()

        menu.addItem(NSMenuItem.separator())

        // Help
        let helpItem = NSMenuItem(title: "使用说明", action: #selector(showHelp), keyEquivalent: "")
        helpItem.target = self
        menu.addItem(helpItem)

        // Quit
        let quitItem = NSMenuItem(title: "退出", action: #selector(quitApplication), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    private func createSectionHeader(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.systemFontSize, weight: .semibold),
            .foregroundColor: NSColor.labelColor
        ]
        item.attributedTitle = NSAttributedString(string: title, attributes: attributes)
        item.isEnabled = false
        return item
    }

    private func addColorSubmenu() {
        let colorMenuItem = NSMenuItem(title: "渐变颜色", action: nil, keyEquivalent: "")
        let colorsSubmenu = NSMenu()

        let predefinedColors: [(name: String, color: NSColor)] = [
            ("黑色", .black),
            ("灰色", .gray),
            ("白色", .white),
            ("红色", NSColor(calibratedRed: 0.9, green: 0.2, blue: 0.2, alpha: 1.0)),
            ("紫色", NSColor(calibratedRed: 0.6, green: 0.2, blue: 0.8, alpha: 1.0)),
            ("蓝色", NSColor(calibratedRed: 0.2, green: 0.4, blue: 0.9, alpha: 1.0)),
            ("绿色", NSColor(calibratedRed: 0.2, green: 0.7, blue: 0.3, alpha: 1.0)),
            ("黄色", NSColor(calibratedRed: 0.9, green: 0.8, blue: 0.2, alpha: 1.0)),
            ("橙色", NSColor(calibratedRed: 0.9, green: 0.5, blue: 0.1, alpha: 1.0))
        ]

        for (name, color) in predefinedColors {
            let colorItem = NSMenuItem(title: name, action: #selector(colorMenuItemSelected(_:)), keyEquivalent: "")
            colorItem.target = self

            let colorView = NSView(frame: NSRect(x: 0, y: 0, width: 14, height: 14))
            colorView.wantsLayer = true
            colorView.layer?.backgroundColor = color.cgColor
            colorView.layer?.cornerRadius = 7
            colorView.layer?.borderWidth = 1
            colorView.layer?.borderColor = NSColor.gray.withAlphaComponent(0.5).cgColor

            let colorImage = NSImage(size: colorView.bounds.size)
            colorImage.lockFocus()
            colorView.layer?.render(in: NSGraphicsContext.current!.cgContext)
            colorImage.unlockFocus()

            colorItem.image = colorImage
            colorItem.representedObject = color

            if self.preferencesService.fadeColor.isClose(to: color) {
                colorItem.state = .on
            }

            colorsSubmenu.addItem(colorItem)
        }

        colorMenuItem.submenu = colorsSubmenu
        menu.addItem(colorMenuItem)
    }

    private func addCameraSubmenu() {
        let cameraMenuItem = NSMenuItem(title: "选择摄像头", action: nil, keyEquivalent: "")
        let cameraSubmenu = NSMenu()
        cameraMenuItem.submenu = cameraSubmenu

        let placeholderItem = NSMenuItem(title: "启用眨眼提醒后选择", action: nil, keyEquivalent: "")
        placeholderItem.isEnabled = false
        cameraSubmenu.addItem(placeholderItem)

        menu.addItem(cameraMenuItem)
    }

    private func addColorTempPresetSubmenu() {
        let presetMenuItem = NSMenuItem(title: "色温预设", action: nil, keyEquivalent: "")
        let presetSubmenu = NSMenu()

        for preset in ColorTemperaturePreset.allCases where preset != .custom {
            let item = NSMenuItem(title: "\(preset.rawValue) (\(preset.temperature)K)", action: #selector(colorTempPresetSelected(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = preset
            item.toolTip = preset.description
            presetSubmenu.addItem(item)
        }

        presetSubmenu.addItem(NSMenuItem.separator())

        // Reset to default
        let resetItem = NSMenuItem(title: "恢复默认", action: #selector(resetColorTemperature(_:)), keyEquivalent: "")
        resetItem.target = self
        presetSubmenu.addItem(resetItem)

        presetMenuItem.submenu = presetSubmenu
        menu.addItem(presetMenuItem)
    }

    private func addSunTimeSubmenu() {
        let sunTimeMenuItem = NSMenuItem(title: "日出日落时间", action: nil, keyEquivalent: "")
        let sunTimeSubmenu = NSMenu()

        // Sunrise time
        let sunriseItem = NSMenuItem(title: "日出: \(String(format: "%02d:%02d", preferencesService.sunriseHour, preferencesService.sunriseMinute))", action: nil, keyEquivalent: "")
        sunriseItem.isEnabled = false
        sunTimeSubmenu.addItem(sunriseItem)

        // Sunset time
        let sunsetItem = NSMenuItem(title: "日落: \(String(format: "%02d:%02d", preferencesService.sunsetHour, preferencesService.sunsetMinute))", action: nil, keyEquivalent: "")
        sunsetItem.isEnabled = false
        sunTimeSubmenu.addItem(sunsetItem)

        sunTimeSubmenu.addItem(NSMenuItem.separator())

        // Manual time setting
        let setTimeItem = NSMenuItem(title: "手动设置...", action: #selector(showSunTimeSettings(_:)), keyEquivalent: "")
        setTimeItem.target = self
        sunTimeSubmenu.addItem(setTimeItem)

        sunTimeMenuItem.submenu = sunTimeSubmenu
        menu.addItem(sunTimeMenuItem)
    }

    private func addGammaSettingsSubmenu() {
        let gammaMenuItem = NSMenuItem(title: "Gamma 校准", action: nil, keyEquivalent: "")
        let gammaSubmenu = NSMenu()

        // Preset gamma profiles
        let presetProfiles: [GammaProfile] = [.normal, .eyeCare, .night, .lateNight]
        for profile in presetProfiles {
            let item = NSMenuItem(title: profile.name, action: #selector(gammaProfileSelected(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = profile
            gammaSubmenu.addItem(item)
        }

        gammaSubmenu.addItem(NSMenuItem.separator())

        // Custom gamma settings
        let customGammaItem = NSMenuItem(title: "自定义 Gamma...", action: #selector(showCustomGammaSettings(_:)), keyEquivalent: "")
        customGammaItem.target = self
        gammaSubmenu.addItem(customGammaItem)

        gammaMenuItem.submenu = gammaSubmenu
        menu.addItem(gammaMenuItem)
    }

    // MARK: - Preference Observers

    private func setupPreferenceObservers() {
        preferencesService.$fadeColor
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newColor in
                self?.updateColorMenuItemStates(newColor)
            }
            .store(in: &cancelBag)

        preferencesService.$earSensitivity
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newValue in
                self?.earSensitivityView?.value = newValue
            }
            .store(in: &cancelBag)

        preferencesService.$blinkReminderEnabled
            .removeDuplicates()
            .debounce(for: .milliseconds(100), scheduler: DispatchQueue.main)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] enabled in
                if enabled {
                    self?.initializeEyeTracking()
                } else {
                    self?.fadeDelayWorkItem?.cancel()
                    self?.fadeDelayWorkItem = nil

                    self?.eyeTrackingCancelBag.removeAll()

                    self?.eyeTrackingService?.stopTracking()
                    self?.eyeTrackingService = nil

                    if let button = self?.statusItem.button,
                       button.image != self?.closedEyeImage {
                        button.image = self?.closedEyeImage
                    }

                    self?.resetCameraSubmenu()
                }

                if let blinkReminderItem = self?.menu.items.first(where: { $0.title == "启用眨眼提醒" }) {
                    blinkReminderItem.state = enabled ? .on : .off
                }
            }
            .store(in: &cancelBag)

        // Listen for break reminder enabled changes
        preferencesService.$breakReminderEnabled
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] enabled in
                if let breakReminderItem = self?.menu.items.first(where: { $0.title == "启用休息提醒" }) {
                    breakReminderItem.state = enabled ? .on : .off
                }
            }
            .store(in: &cancelBag)

        // Listen for color temperature enabled changes
        preferencesService.$colorTempEnabled
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] enabled in
                if let colorTempItem = self?.menu.items.first(where: { $0.title == "启用护眼色温" }) {
                    colorTempItem.state = enabled ? .on : .off
                }
            }
            .store(in: &cancelBag)

        // Listen for current temperature changes
        colorTemperatureService.$currentTemperature
            .receive(on: DispatchQueue.main)
            .sink { [weak self] temp in
                self?.currentTempLabel?.title = "当前色温: \(temp)K"
            }
            .store(in: &cancelBag)

        // Listen for auto location changes
        preferencesService.$useAutoLocation
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] enabled in
                if let autoLocationItem = self?.menu.items.first(where: { $0.title == "自动获取日出日落时间" }) {
                    autoLocationItem.state = enabled ? .on : .off
                }
            }
            .store(in: &cancelBag)
    }

    // MARK: - Actions

    @objc private func toggleBlinkReminder(_ sender: NSMenuItem) {
        let enabled = sender.state != .on

        if enabled {
            PermissionsService.shared.checkCameraAccess { [weak self] granted in
                DispatchQueue.main.async {
                    if granted {
                        sender.state = .on
                        self?.preferencesService.blinkReminderEnabled = true
                    } else {
                        sender.state = .off
                        self?.preferencesService.blinkReminderEnabled = false

                        let alert = NSAlert()
                        alert.messageText = "需要摄像头权限"
                        alert.informativeText = "眨眼提醒需要使用摄像头。是否打开系统设置？"
                        alert.addButton(withTitle: "打开设置")
                        alert.addButton(withTitle: "取消")

                        if alert.runModal() == .alertFirstButtonReturn {
                            PermissionsService.shared.openSystemPreferences()
                        }
                    }
                }
            }
        } else {
            sender.state = .off
            self.preferencesService.blinkReminderEnabled = false
        }
    }

    @objc private func colorMenuItemSelected(_ sender: NSMenuItem) {
        guard let color = sender.representedObject as? NSColor else { return }

        preferencesService.fadeColor = color
        fadeService.updateFadeColor(color, animated: true)

        if let submenu = sender.menu {
            for item in submenu.items {
                item.state = (item == sender) ? .on : .off
            }
        }
    }

    @objc private func toggleBreakReminder(_ sender: NSMenuItem) {
        let enabled = sender.state != .on
        sender.state = enabled ? .on : .off
        preferencesService.breakReminderEnabled = enabled
    }

    @objc private func toggleColorTemperature(_ sender: NSMenuItem) {
        let enabled = sender.state != .on
        sender.state = enabled ? .on : .off
        preferencesService.colorTempEnabled = enabled
    }

    @objc private func toggleAutoLocation(_ sender: NSMenuItem) {
        let enabled = sender.state != .on
        sender.state = enabled ? .on : .off
        preferencesService.useAutoLocation = enabled

        if enabled {
            colorTemperatureService.requestLocation()
        }
    }

    @objc private func colorTempPresetSelected(_ sender: NSMenuItem) {
        guard let preset = sender.representedObject as? ColorTemperaturePreset else { return }
        colorTemperatureService.applyPreset(preset)

        // Update slider values to match preset
        preferencesService.dayTemperature = preset.temperature
        dayTempView?.value = Double(preset.temperature)
    }

    @objc private func resetColorTemperature(_ sender: NSMenuItem) {
        colorTemperatureService.resetToDefaultGamma()
        preferencesService.dayTemperature = Constants.defaultDayTemperature
        preferencesService.nightTemperature = Constants.defaultNightTemperature
        dayTempView?.value = Double(Constants.defaultDayTemperature)
        nightTempView?.value = Double(Constants.defaultNightTemperature)
    }

    @objc private func gammaProfileSelected(_ sender: NSMenuItem) {
        guard let profile = sender.representedObject as? GammaProfile else { return }
        colorTemperatureService.applyGammaProfile(profile)
    }

    @objc private func showSunTimeSettings(_ sender: NSMenuItem) {
        let window = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 350, height: 250),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )

        window.title = "日出日落时间设置"
        window.level = .floating

        let contentView = NSHostingView(rootView: SunTimeSettingsView(preferencesService: preferencesService))
        window.contentView = contentView

        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func showCustomGammaSettings(_ sender: NSMenuItem) {
        let window = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 450),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )

        window.title = "自定义 Gamma 校准"
        window.level = .floating

        let contentView = NSHostingView(rootView: CustomGammaSettingsView(service: colorTemperatureService))
        window.contentView = contentView

        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func showHelp() {
        let window = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 500, height: 400),
            styleMask: [.titled, .closable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        window.title = "VisionGuard 使用说明"
        window.isFloatingPanel = true
        window.becomesKeyOnlyIfNeeded = true
        window.level = NSWindow.Level.floating

        if let screenFrame = NSScreen.main?.visibleFrame {
            let windowWidth = window.frame.width
            let xPosition = screenFrame.origin.x + (screenFrame.width - windowWidth) / 2
            let yPosition = screenFrame.origin.y + screenFrame.height - 10
            window.setFrameTopLeftPoint(NSPoint(x: xPosition, y: yPosition))
        } else {
            window.center()
        }

        let contentView = NSHostingView(rootView: HelpView())
        window.contentView = contentView

        window.makeKeyAndOrderFront(nil as AnyObject?)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func quitApplication() {
        prepareForAppTermination()
        NSApplication.shared.terminate(self)
    }

    // MARK: - Eye Tracking

    func initializeEyeTrackingIfEnabled() {
        if preferencesService.blinkReminderEnabled {
            initializeEyeTracking()
        }
    }

    private func initializeEyeTracking() {
        PermissionsService.shared.checkCameraAccess { [weak self] granted in
            guard let self = self else { return }

            if granted {
                DispatchQueue.main.async {
                    self.eyeTrackingService = EyeTrackingService()

                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        self.eyeTrackingService?.startTracking()
                        self.setupEyeTrackingObservers()
                    }
                }
            } else {
                DispatchQueue.main.async {
                    self.preferencesService.blinkReminderEnabled = false

                    if let blinkReminderItem = self.menu.items.first(where: { $0.title == "启用眨眼提醒" }) {
                        blinkReminderItem.state = .off
                    }

                    if let button = self.statusItem.button {
                        button.image = self.closedEyeImage
                    }
                }
            }
        }
    }

    private func setupEyeTrackingObservers() {
        guard let service = eyeTrackingService else {
            print("Warning: Attempted to setup observers with nil eye tracking service")
            return
        }

        eyeTrackingCancelBag.removeAll()

        service.$availableCameras
            .receive(on: DispatchQueue.main)
            .sink { [weak self] cameras in
                self?.updateCameraSubmenu(with: cameras)
            }
            .store(in: &eyeTrackingCancelBag)

        service.$isEyeOpen
            .removeDuplicates()
            .debounce(for: .milliseconds(50), scheduler: DispatchQueue.main)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isOpen in
                guard let self = self else { return }

                if let button = self.statusItem.button,
                   button.image != (isOpen ? self.openEyeImage : self.closedEyeImage) {
                    button.image = isOpen ? self.openEyeImage : self.closedEyeImage
                    print("Status bar icon updated to: \(isOpen ? "OPEN EYE" : "CLOSED EYE")")
                }

                if isOpen {
                    self.fadeDelayWorkItem?.cancel()

                    let threshold = self.preferencesService.blinkThreshold
                    let workItem = DispatchWorkItem { [weak self] in
                        if self?.eyeTrackingService?.isEyeOpen == true {
                            print("APPLYING FADE: Eye open threshold (\(threshold)s) exceeded")
                            self?.fadeService.applyFade()
                        }
                    }

                    self.fadeDelayWorkItem = workItem

                    DispatchQueue.main.asyncAfter(deadline: .now() + threshold, execute: workItem)
                    print("Scheduled fade timer with \(threshold)s threshold")
                } else {
                    if let workItem = self.fadeDelayWorkItem, !workItem.isCancelled {
                        print("Cancelling pending fade timer")
                        workItem.cancel()
                    }
                    self.fadeDelayWorkItem = nil

                    if self.fadeService.isFaded {
                        print("REMOVING FADE: Eyes closed")
                        self.fadeService.removeFade()
                    }
                }
            }
            .store(in: &eyeTrackingCancelBag)
    }

    // MARK: - Camera Submenu

    private func updateCameraSubmenu(with cameras: [(id: String, name: String)]) {
        guard let cameraMenuItem = menu.items.first(where: { $0.title == "选择摄像头" }),
              let submenu = cameraMenuItem.submenu else {
            return
        }

        submenu.removeAllItems()

        if cameras.isEmpty {
            let noCamerasItem = NSMenuItem(title: "未检测到摄像头", action: nil, keyEquivalent: "")
            noCamerasItem.isEnabled = false
            submenu.addItem(noCamerasItem)
            return
        }

        let selectedCameraID = preferencesService.selectedCameraID

        for camera in cameras {
            let cameraItem = NSMenuItem(title: camera.name, action: #selector(cameraMenuItemSelected(_:)), keyEquivalent: "")
            cameraItem.target = self
            cameraItem.representedObject = camera.id

            if camera.id == selectedCameraID {
                cameraItem.state = .on
            }

            submenu.addItem(cameraItem)
        }

        print("Updated camera submenu with \(cameras.count) camera(s)")
    }

    @objc private func cameraMenuItemSelected(_ sender: NSMenuItem) {
        guard let cameraID = sender.representedObject as? String else { return }

        preferencesService.selectedCameraID = cameraID
        eyeTrackingService?.switchCamera(to: cameraID)

        if let submenu = sender.menu {
            for item in submenu.items {
                item.state = (item == sender) ? .on : .off
            }
        }
    }

    private func resetCameraSubmenu() {
        guard let cameraMenuItem = menu.items.first(where: { $0.title == "选择摄像头" }),
              let submenu = cameraMenuItem.submenu else {
            return
        }

        submenu.removeAllItems()

        let placeholderItem = NSMenuItem(title: "启用眨眼提醒后选择", action: nil, keyEquivalent: "")
        placeholderItem.isEnabled = false
        submenu.addItem(placeholderItem)
    }

    private func updateColorMenuItemStates(_ newColor: NSColor) {
        if let colorMenuItem = menu.items.first(where: { $0.title == "渐变颜色" }),
           let submenu = colorMenuItem.submenu {
            for item in submenu.items {
                if let itemColor = item.representedObject as? NSColor {
                    item.state = newColor.isClose(to: itemColor) ? .on : .off
                }
            }
        }
    }

    // MARK: - Cleanup

    func prepareForAppTermination() {
        print("Preparing StatusBarController for app termination")

        fadeDelayWorkItem?.cancel()
        fadeDelayWorkItem = nil

        eyeTrackingCancelBag.removeAll()

        if let trackingService = eyeTrackingService {
            trackingService.prepareForTermination()
        }

        eyeTrackingService = nil

        print("StatusBarController termination preparation completed")
    }
}

// MARK: - Help View

struct HelpView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("VisionGuard 护眼卫士")
                    .font(.title2)
                    .fontWeight(.bold)

                Text("VisionGuard 是一款 macOS 护眼应用，帮助您保护眼睛健康。")
                    .font(.body)

                Divider()

                Text("功能说明：")
                    .fontWeight(.medium)

                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top) {
                        Text("1.")
                        Text("眨眼提醒：使用摄像头检测您的眨眼频率，当您长时间不眨眼时，屏幕会渐变提醒您眨眼。")
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    HStack(alignment: .top) {
                        Text("2.")
                        Text("休息提醒：遵循 20-20-20 规则，每工作一段时间后提醒您休息。可自定义工作间隔和休息时间，支持跳过或稍后提醒。")
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    HStack(alignment: .top) {
                        Text("3.")
                        Text("护眼色温：根据日出日落自动调整屏幕色温，减少蓝光对眼睛和睡眠的影响。支持手动设置时间或自动获取位置计算。可自定义Gamma曲线。")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Divider()

                Text("使用提示：")
                    .fontWeight(.medium)

                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top) {
                        Text("•")
                        Text("确保摄像头能够清晰地看到您的眼睛")
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    HStack(alignment: .top) {
                        Text("•")
                        Text("佩戴眼镜可能会影响检测精度")
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    HStack(alignment: .top) {
                        Text("•")
                        Text("支持选择外置摄像头或 iPhone 连续互通摄像头")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer()
            }
            .padding()
        }
        .frame(minWidth: 400, maxWidth: .infinity, minHeight: 300, maxHeight: .infinity)
    }
}

// MARK: - Sun Time Settings View

struct SunTimeSettingsView: View {
    @ObservedObject var preferencesService: PreferencesService
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("日出日落时间设置")
                .font(.headline)

            Text("设置您所在地区的日出和日落时间，用于自动调整屏幕色温。")
                .font(.caption)
                .foregroundColor(.secondary)

            Divider()

            // Sunrise time
            HStack {
                Text("日出时间:")
                    .frame(width: 80, alignment: .leading)
                Picker("时", selection: $preferencesService.sunriseHour) {
                    ForEach(0..<24, id: \.self) { hour in
                        Text(String(format: "%02d", hour)).tag(hour)
                    }
                }
                .frame(width: 70)
                Text(":")
                Picker("分", selection: $preferencesService.sunriseMinute) {
                    ForEach([0, 15, 30, 45], id: \.self) { minute in
                        Text(String(format: "%02d", minute)).tag(minute)
                    }
                }
                .frame(width: 70)
            }

            // Sunset time
            HStack {
                Text("日落时间:")
                    .frame(width: 80, alignment: .leading)
                Picker("时", selection: $preferencesService.sunsetHour) {
                    ForEach(0..<24, id: \.self) { hour in
                        Text(String(format: "%02d", hour)).tag(hour)
                    }
                }
                .frame(width: 70)
                Text(":")
                Picker("分", selection: $preferencesService.sunsetMinute) {
                    ForEach([0, 15, 30, 45], id: \.self) { minute in
                        Text(String(format: "%02d", minute)).tag(minute)
                    }
                }
                .frame(width: 70)
            }

            Divider()

            // Transition duration
            HStack {
                Text("过渡时间:")
                    .frame(width: 80, alignment: .leading)
                Slider(value: Binding(
                    get: { Double(preferencesService.transitionDuration) },
                    set: { preferencesService.transitionDuration = Int($0) }
                ), in: 15...120, step: 15)
                Text("\(preferencesService.transitionDuration) 分钟")
                    .frame(width: 60)
            }

            Text("过渡时间指日出/日落前后色温变化所需的时间。")
                .font(.caption)
                .foregroundColor(.secondary)

            Spacer()
        }
        .padding()
        .frame(width: 350, height: 250)
    }
}

// MARK: - Custom Gamma Settings View

struct CustomGammaSettingsView: View {
    @ObservedObject var service: ColorTemperatureService
    @State private var redGamma: Double = 1.0
    @State private var greenGamma: Double = 1.0
    @State private var blueGamma: Double = 1.0
    @State private var redMax: Double = 1.0
    @State private var greenMax: Double = 1.0
    @State private var blueMax: Double = 1.0
    @State private var profileName: String = "自定义配置"

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("自定义 Gamma 校准")
                .font(.headline)

            Text("调整RGB通道的Gamma值和最大亮度，实时预览效果。")
                .font(.caption)
                .foregroundColor(.secondary)

            Divider()

            // Red channel
            VStack(alignment: .leading, spacing: 4) {
                Text("红色通道")
                    .font(.subheadline)
                    .foregroundColor(.red)
                HStack {
                    Text("Gamma:")
                    Slider(value: $redGamma, in: 0.5...2.0, step: 0.1) { _ in applyGamma() }
                    Text(String(format: "%.1f", redGamma))
                        .frame(width: 40)
                }
                HStack {
                    Text("最大值:")
                    Slider(value: $redMax, in: 0.3...1.0, step: 0.05) { _ in applyGamma() }
                    Text(String(format: "%.2f", redMax))
                        .frame(width: 40)
                }
            }

            // Green channel
            VStack(alignment: .leading, spacing: 4) {
                Text("绿色通道")
                    .font(.subheadline)
                    .foregroundColor(.green)
                HStack {
                    Text("Gamma:")
                    Slider(value: $greenGamma, in: 0.5...2.0, step: 0.1) { _ in applyGamma() }
                    Text(String(format: "%.1f", greenGamma))
                        .frame(width: 40)
                }
                HStack {
                    Text("最大值:")
                    Slider(value: $greenMax, in: 0.3...1.0, step: 0.05) { _ in applyGamma() }
                    Text(String(format: "%.2f", greenMax))
                        .frame(width: 40)
                }
            }

            // Blue channel
            VStack(alignment: .leading, spacing: 4) {
                Text("蓝色通道")
                    .font(.subheadline)
                    .foregroundColor(.blue)
                HStack {
                    Text("Gamma:")
                    Slider(value: $blueGamma, in: 0.5...2.0, step: 0.1) { _ in applyGamma() }
                    Text(String(format: "%.1f", blueGamma))
                        .frame(width: 40)
                }
                HStack {
                    Text("最大值:")
                    Slider(value: $blueMax, in: 0.3...1.0, step: 0.05) { _ in applyGamma() }
                    Text(String(format: "%.2f", blueMax))
                        .frame(width: 40)
                }
            }

            Divider()

            // Save profile
            HStack {
                TextField("配置名称", text: $profileName)
                    .textFieldStyle(RoundedBorderTextFieldStyle())

                Button("保存配置") {
                    let profile = GammaProfile(
                        name: profileName,
                        redMax: Float(redMax), redGamma: Float(redGamma),
                        greenMax: Float(greenMax), greenGamma: Float(greenGamma),
                        blueMax: Float(blueMax), blueGamma: Float(blueGamma)
                    )
                    service.saveCustomProfile(profile)
                }

                Button("重置") {
                    resetToDefault()
                }
            }

            Spacer()
        }
        .padding()
        .frame(width: 400, height: 450)
    }

    private func applyGamma() {
        service.setCustomGammaFull(
            redMin: 0, redMax: Float(redMax), redGamma: Float(redGamma),
            greenMin: 0, greenMax: Float(greenMax), greenGamma: Float(greenGamma),
            blueMin: 0, blueMax: Float(blueMax), blueGamma: Float(blueGamma)
        )
    }

    private func resetToDefault() {
        redGamma = 1.0
        greenGamma = 1.0
        blueGamma = 1.0
        redMax = 1.0
        greenMax = 1.0
        blueMax = 1.0
        service.resetToDefaultGamma()
    }
}

// MARK: - NSColor Extension

extension NSColor {
    func isClose(to other: NSColor) -> Bool {
        guard let selfRGB = self.usingColorSpace(.sRGB),
              let otherRGB = other.usingColorSpace(.sRGB) else {
            return false
        }

        var selfRed: CGFloat = 0
        var selfGreen: CGFloat = 0
        var selfBlue: CGFloat = 0
        var otherRed: CGFloat = 0
        var otherGreen: CGFloat = 0
        var otherBlue: CGFloat = 0

        selfRGB.getRed(&selfRed, green: &selfGreen, blue: &selfBlue, alpha: nil)
        otherRGB.getRed(&otherRed, green: &otherGreen, blue: &otherBlue, alpha: nil)

        let threshold: CGFloat = 0.1
        let redDiff = abs(selfRed - otherRed)
        let greenDiff = abs(selfGreen - otherGreen)
        let blueDiff = abs(selfBlue - otherBlue)

        return redDiff < threshold && greenDiff < threshold && blueDiff < threshold
    }
}
