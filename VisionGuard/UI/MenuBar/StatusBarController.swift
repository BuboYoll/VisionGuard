//
//  StatusBarController.swift
//  VisionGuard
//
//  护眼卫士 - macOS护眼应用
//
//  简化菜单栏控制器，详细设置移至设置窗口
//

import Foundation
import AppKit
import SwiftUI
import Combine

// MARK: - StatusBarController

class StatusBarController {
    private var statusItem: NSStatusItem
    private var menu: NSMenu
    private var preferencesService = PreferencesService.shared
    private var fadeService = FadeService.shared
    private var breakReminderService = BreakReminderService.shared
    private var colorTemperatureService = ColorTemperatureService.shared
    private var postureService = PostureDetectionService.shared
    private var eyeTrackingService: EyeTrackingService?

    // Menu items that need to be updated
    private var blinkReminderMenuItem: NSMenuItem?
    private var postureReminderMenuItem: NSMenuItem?
    private var breakReminderMenuItem: NSMenuItem?
    private var colorTempMenuItem: NSMenuItem?

    private var cancelBag = Set<AnyCancellable>()
    private var eyeTrackingCancelBag = Set<AnyCancellable>()

    // Icons for menu bar - dynamically generated based on style
    private var currentIconStyle: String = "eye"
    private var isAnimating = false
    private var animationTimer: Timer?

    // Parrot animation state
    private var parrotOpenEyeDelayWorkItem: DispatchWorkItem?

    private func getClosedIcon(for style: String) -> NSImage {
        let symbolName: String
        switch style {
        case "cat":
            symbolName = "cat"
        case "parrot":
            // Parrot uses bird symbol, we'll flip direction on blink
            return createParrotIcon(open: false)
        case "custom":
            // 使用自定义图标
            if let customIcon = createCustomIcon(open: false) {
                return customIcon
            }
            // 如果自定义图标不存在，回退到默认
            symbolName = "eye.slash"
        default:
            symbolName = "eye.slash"
        }
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Closed") ?? NSImage()
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = true
        return image
    }

    private func getOpenIcon(for style: String) -> NSImage {
        let symbolName: String
        switch style {
        case "cat":
            symbolName = "cat.fill"
        case "parrot":
            // Parrot uses bird symbol
            return createParrotIcon(open: true)
        case "custom":
            // 使用自定义图标
            if let customIcon = createCustomIcon(open: true) {
                return customIcon
            }
            // 如果自定义图标不存在，回退到默认
            symbolName = "eye"
        default:
            symbolName = "eye"
        }
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Open") ?? NSImage()
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = true
        return image
    }

    private func createCustomIcon(open: Bool) -> NSImage? {
        let iconPath = open ? preferencesService.customOpenEyeIconPath : preferencesService.customClosedEyeIconPath
        guard let path = iconPath, let image = NSImage(contentsOfFile: path) else {
            return nil
        }

        // 调整大小适合菜单栏 (约18-22像素高)
        let targetHeight: CGFloat = 20
        let aspectRatio = image.size.width / image.size.height
        let targetWidth = targetHeight * aspectRatio

        let newSize = NSSize(width: targetWidth, height: targetHeight)
        let resizedImage = NSImage(size: newSize, flipped: false) { rect in
            image.draw(in: rect,
                      from: NSRect(origin: .zero, size: image.size),
                      operation: .sourceOver,
                      fraction: 1.0)
            return true
        }

        // 自定义图标不使用 template 模式，保留原始颜色
        resizedImage.isTemplate = false
        return resizedImage
    }

    private func createParrotIcon(open: Bool) -> NSImage {
        // 从 Assets 加载鹦鹉图片
        let imageName = open ? "ParrotOpen" : "ParrotClosed"

        if let image = NSImage(named: imageName),
           let transparentImage = removeBackgroundColor(from: image) {
            // 调整大小适合菜单栏 (约18-22像素高)
            let targetHeight: CGFloat = 20
            let aspectRatio = transparentImage.size.width / transparentImage.size.height
            let targetWidth = targetHeight * aspectRatio

            let newSize = NSSize(width: targetWidth, height: targetHeight)
            let resizedImage = NSImage(size: newSize, flipped: false) { rect in
                transparentImage.draw(in: rect,
                          from: NSRect(origin: .zero, size: transparentImage.size),
                          operation: .sourceOver,
                          fraction: 1.0)
                return true
            }

            resizedImage.isTemplate = false
            return resizedImage
        }

        // 备用：如果图片未找到，使用 SF Symbol
        let symbolName = open ? "bird.fill" : "bird"
        let fallbackImage = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Parrot") ?? NSImage()
        fallbackImage.size = NSSize(width: 18, height: 18)
        fallbackImage.isTemplate = true
        return fallbackImage
    }

    /// 移除图片中的浅蓝色背景，使其透明
    private func removeBackgroundColor(from image: NSImage) -> NSImage? {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return image
        }

        let width = cgImage.width
        let height = cgImage.height

        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return image
        }

        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        guard let data = context.data else { return image }

        let pixels = data.bindMemory(to: UInt8.self, capacity: width * height * 4)

        // 移除浅蓝色背景 (RGB 约 135, 206, 235 或类似颜色)
        for y in 0..<height {
            for x in 0..<width {
                let offset = (y * width + x) * 4
                let r = pixels[offset]
                let g = pixels[offset + 1]
                let b = pixels[offset + 2]

                // 检测浅蓝色背景 (允许一定误差范围)
                let isLightBlue = r > 100 && r < 180 &&
                                  g > 180 && g < 230 &&
                                  b > 200 && b < 255

                // 也检测白色和接近白色
                let isWhite = r > 240 && g > 240 && b > 240

                if isLightBlue || isWhite {
                    // 设置为透明
                    pixels[offset + 3] = 0  // Alpha = 0
                }
            }
        }

        guard let newCGImage = context.makeImage() else { return image }

        let newImage = NSImage(cgImage: newCGImage, size: NSSize(width: width, height: height))
        return newImage
    }

    // Legacy properties for backward compatibility
    private var closedEyeImage: NSImage {
        getClosedIcon(for: preferencesService.blinkIconStyle)
    }

    private var openEyeImage: NSImage {
        getOpenIcon(for: preferencesService.blinkIconStyle)
    }

    // Work item for delayed fade action
    private var fadeDelayWorkItem: DispatchWorkItem?

    // Eye detection alert tracking
    private var eyeDetectionAlertWindow: NSWindow?
    private var hasShownEyeDetectionAlert: Bool = false

    init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        menu = NSMenu()
        menu.autoenablesItems = false

        // 设置初始图标 - 在所有属性初始化后
        if let button = statusItem.button {
            let initialIcon = getClosedIcon(for: preferencesService.blinkIconStyle)
            button.image = initialIcon
        }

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
        // 眨眼提醒
        let blinkReminderItem = NSMenuItem(
            title: blinkReminderMenuTitle(),
            action: #selector(toggleBlinkReminder(_:)),
            keyEquivalent: ""
        )
        blinkReminderItem.target = self
        menu.addItem(blinkReminderItem)
        self.blinkReminderMenuItem = blinkReminderItem

        // 颈前伸提醒
        let postureReminderItem = NSMenuItem(
            title: postureReminderMenuTitle(),
            action: #selector(togglePostureReminder(_:)),
            keyEquivalent: ""
        )
        postureReminderItem.target = self
        menu.addItem(postureReminderItem)
        self.postureReminderMenuItem = postureReminderItem

        // 休息提醒
        let breakReminderItem = NSMenuItem(
            title: breakReminderMenuTitle(),
            action: #selector(toggleBreakReminder(_:)),
            keyEquivalent: ""
        )
        breakReminderItem.target = self
        menu.addItem(breakReminderItem)
        self.breakReminderMenuItem = breakReminderItem

        // 护眼色温
        let colorTempItem = NSMenuItem(
            title: colorTempMenuTitle(),
            action: #selector(toggleColorTemperature(_:)),
            keyEquivalent: ""
        )
        colorTempItem.target = self
        menu.addItem(colorTempItem)
        self.colorTempMenuItem = colorTempItem

        menu.addItem(NSMenuItem.separator())

        // 设置...
        let settingsItem = NSMenuItem(title: "设置...", action: #selector(showSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(NSMenuItem.separator())

        // 使用说明
        let helpItem = NSMenuItem(title: "使用说明", action: #selector(showHelp), keyEquivalent: "")
        helpItem.target = self
        menu.addItem(helpItem)

        // 退出
        let quitItem = NSMenuItem(title: "退出", action: #selector(quitApplication), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    // MARK: - Menu Title Helpers

    private func blinkReminderMenuTitle() -> String {
        let status = preferencesService.blinkReminderEnabled ? "已启用" : "已禁用"
        return "眨眼提醒: \(status)"
    }

    private func postureReminderMenuTitle() -> String {
        let status = preferencesService.postureReminderEnabled ? "已启用" : "已禁用"
        return "颈前伸提醒: \(status)"
    }

    private func breakReminderMenuTitle() -> String {
        if preferencesService.breakReminderEnabled {
            let remainingSeconds = breakReminderService.remainingWorkSeconds
            let totalSeconds = preferencesService.workInterval * 60

            if remainingSeconds > 0 {
                let minutes = remainingSeconds / 60
                let seconds = remainingSeconds % 60
                let remainingStr = String(format: "%d:%02d", minutes, seconds)
                let totalStr = String(format: "%d:00", preferencesService.workInterval)
                return "休息提醒: \(remainingStr) / \(totalStr)"
            } else {
                return "休息提醒: 已启用"
            }
        } else {
            return "休息提醒: 已禁用"
        }
    }

    private func colorTempMenuTitle() -> String {
        if preferencesService.colorTempEnabled {
            let temp = colorTemperatureService.currentTemperature
            let mode = preferencesService.colorTempAutoMode ? "自动" : "手动"
            return "护眼色温: \(mode) (\(temp)K)"
        } else {
            return "护眼色温: 已禁用"
        }
    }

    // MARK: - Preference Observers

    private func setupPreferenceObservers() {
        // 监听眨眼提醒状态变化
        // 注意：摄像头服务被眨眼提醒和颈前伸提醒共享，只有两者都关闭时才真正停止
        preferencesService.$blinkReminderEnabled
            .removeDuplicates()
            .debounce(for: .milliseconds(100), scheduler: DispatchQueue.main)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] enabled in
                guard let self = self else { return }

                if enabled {
                    self.initializeEyeTracking()
                } else {
                    // 取消未触发的眨眼渐变、清掉正在显示的眨眼渐变
                    self.fadeDelayWorkItem?.cancel()
                    self.fadeDelayWorkItem = nil
                    self.fadeService.removeFade(mode: .blink)

                    self.tearDownEyeTrackingIfUnused()
                }

                // 更新菜单标题
                self.blinkReminderMenuItem?.title = self.blinkReminderMenuTitle()
            }
            .store(in: &cancelBag)

        // 监听颈前伸提醒状态变化
        preferencesService.$postureReminderEnabled
            .removeDuplicates()
            .debounce(for: .milliseconds(100), scheduler: DispatchQueue.main)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] enabled in
                guard let self = self else { return }

                if enabled {
                    self.initializeEyeTracking()
                } else {
                    // PostureDetectionService 自身会停止脉冲提醒
                    self.tearDownEyeTrackingIfUnused()
                }

                self.postureReminderMenuItem?.title = self.postureReminderMenuTitle()
            }
            .store(in: &cancelBag)

        // 监听图标样式变化
        preferencesService.$blinkIconStyle
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newStyle in
                guard let self = self else { return }
                self.currentIconStyle = newStyle
                // 更新当前显示的图标
                if let button = self.statusItem.button {
                    if self.preferencesService.blinkReminderEnabled {
                        button.image = self.closedEyeImage
                    }
                }
            }
            .store(in: &cancelBag)

        // 监听自定义图标路径变化
        preferencesService.$customOpenEyeIconPath
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self else { return }
                if self.preferencesService.blinkIconStyle == "custom" {
                    if let button = self.statusItem.button {
                        button.image = self.openEyeImage
                    }
                }
            }
            .store(in: &cancelBag)

        preferencesService.$customClosedEyeIconPath
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self else { return }
                if self.preferencesService.blinkIconStyle == "custom" {
                    if let button = self.statusItem.button {
                        button.image = self.closedEyeImage
                    }
                }
            }
            .store(in: &cancelBag)

        // 监听休息提醒状态变化
        preferencesService.$breakReminderEnabled
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self else { return }
                self.breakReminderMenuItem?.title = self.breakReminderMenuTitle()
            }
            .store(in: &cancelBag)

        // 监听休息倒计时变化（每秒更新菜单标题）
        breakReminderService.$remainingWorkSeconds
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self else { return }
                self.breakReminderMenuItem?.title = self.breakReminderMenuTitle()
            }
            .store(in: &cancelBag)

        // 监听色温启用状态变化
        preferencesService.$colorTempEnabled
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self else { return }
                self.colorTempMenuItem?.title = self.colorTempMenuTitle()
            }
            .store(in: &cancelBag)

        // 监听色温模式变化（手动/自动）
        preferencesService.$colorTempAutoMode
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self else { return }
                self.colorTempMenuItem?.title = self.colorTempMenuTitle()
            }
            .store(in: &cancelBag)

        // 监听当前色温变化
        colorTemperatureService.$currentTemperature
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self else { return }
                self.colorTempMenuItem?.title = self.colorTempMenuTitle()
            }
            .store(in: &cancelBag)
    }

    // MARK: - Actions

    @objc private func toggleBlinkReminder(_ sender: NSMenuItem) {
        let currentlyEnabled = preferencesService.blinkReminderEnabled

        if !currentlyEnabled {
            // 尝试启用 - 需要检查摄像头权限
            PermissionsService.shared.checkCameraAccess { [weak self] granted in
                DispatchQueue.main.async {
                    if granted {
                        self?.preferencesService.blinkReminderEnabled = true
                    } else {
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
            // 禁用
            preferencesService.blinkReminderEnabled = false
        }
    }

    @objc private func togglePostureReminder(_ sender: NSMenuItem) {
        let currentlyEnabled = preferencesService.postureReminderEnabled

        if !currentlyEnabled {
            // 尝试启用 - 需要检查摄像头权限
            PermissionsService.shared.checkCameraAccess { [weak self] granted in
                DispatchQueue.main.async {
                    if granted {
                        self?.preferencesService.postureReminderEnabled = true
                    } else {
                        let alert = NSAlert()
                        alert.messageText = "需要摄像头权限"
                        alert.informativeText = "颈前伸提醒需要使用摄像头。是否打开系统设置？"
                        alert.addButton(withTitle: "打开设置")
                        alert.addButton(withTitle: "取消")

                        if alert.runModal() == .alertFirstButtonReturn {
                            PermissionsService.shared.openSystemPreferences()
                        }
                    }
                }
            }
        } else {
            preferencesService.postureReminderEnabled = false
        }
    }

    @objc private func toggleBreakReminder(_ sender: NSMenuItem) {
        preferencesService.breakReminderEnabled = !preferencesService.breakReminderEnabled
    }

    @objc private func toggleColorTemperature(_ sender: NSMenuItem) {
        preferencesService.colorTempEnabled = !preferencesService.colorTempEnabled
    }

    @objc private func showSettings() {
        SettingsWindowController.show()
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
        if preferencesService.blinkReminderEnabled || preferencesService.postureReminderEnabled {
            initializeEyeTracking()
        }
    }

    /// 两个功能都不再需要摄像头时，停止并释放眼动追踪服务
    private func tearDownEyeTrackingIfUnused() {
        guard !preferencesService.blinkReminderEnabled,
              !preferencesService.postureReminderEnabled else { return }

        eyeTrackingCancelBag.removeAll()

        postureService.eyeTrackingService = nil
        eyeTrackingService?.stopTracking()
        eyeTrackingService = nil

        if let button = statusItem.button,
           button.image != closedEyeImage {
            button.image = closedEyeImage
        }

        // 重置眼睛检测提示状态
        dismissEyeDetectionAlert()
        hasShownEyeDetectionAlert = false
    }

    private func initializeEyeTracking() {
        // 摄像头服务已在运行（另一个功能先启用了），无需重建
        if eyeTrackingService != nil {
            return
        }

        PermissionsService.shared.checkCameraAccess { [weak self] granted in
            guard let self = self else { return }

            if granted {
                DispatchQueue.main.async {
                    // 权限回调期间可能已被并发初始化
                    guard self.eyeTrackingService == nil else { return }

                    self.eyeTrackingService = EyeTrackingService()

                    // 设置 BreakReminderService 的 eyeTrackingService 引用，用于眨眼统计
                    BreakReminderService.shared.eyeTrackingService = self.eyeTrackingService

                    // 姿势检测订阅同一个摄像头服务的人脸几何数据
                    self.postureService.eyeTrackingService = self.eyeTrackingService

                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        self.eyeTrackingService?.startTracking()
                        self.setupEyeTrackingObservers()
                    }
                }
            } else {
                DispatchQueue.main.async {
                    self.preferencesService.blinkReminderEnabled = false
                    self.preferencesService.postureReminderEnabled = false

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

        service.$isEyeOpen
            .removeDuplicates()
            .debounce(for: .milliseconds(50), scheduler: DispatchQueue.main)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isOpen in
                guard let self = self else { return }

                // 更新状态栏图标
                if isOpen {
                    // 睁眼：取消之前的延迟任务
                    self.parrotOpenEyeDelayWorkItem?.cancel()

                    if self.preferencesService.blinkIconStyle == "parrot" {
                        // 鹦鹉图标：延迟0.2秒后显示睁眼图标，让用户看到墨镜
                        let workItem = DispatchWorkItem { [weak self] in
                            guard let self = self else { return }
                            if let button = self.statusItem.button {
                                button.image = self.openEyeImage
                                print("Status bar icon updated to: OPEN EYE (after delay)")
                            }
                        }
                        self.parrotOpenEyeDelayWorkItem = workItem
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: workItem)
                    } else {
                        // 其他图标：立即更新
                        if let button = self.statusItem.button {
                            button.image = self.openEyeImage
                            print("Status bar icon updated to: OPEN EYE")
                        }
                    }
                } else {
                    // 闭眼：立即显示闭眼图标（墨镜鹦鹉）
                    self.parrotOpenEyeDelayWorkItem?.cancel()
                    if let button = self.statusItem.button {
                        button.image = self.closedEyeImage
                        print("Status bar icon updated to: CLOSED EYE")
                    }
                }

                // 眨眼渐变只在眨眼提醒启用时安排（摄像头可能只为姿势检测在运行）
                guard self.preferencesService.blinkReminderEnabled else { return }

                if isOpen {
                    self.fadeDelayWorkItem?.cancel()

                    let threshold = self.preferencesService.blinkThreshold
                    let workItem = DispatchWorkItem { [weak self] in
                        if self?.eyeTrackingService?.isEyeOpen == true {
                            print("APPLYING FADE: Eye open threshold (\(threshold)s) exceeded")
                            self?.fadeService.applyFade(mode: .blink)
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
                        self.fadeService.removeFade(mode: .blink)
                    }
                }
            }
            .store(in: &eyeTrackingCancelBag)

        // 监听眼睛未检测到的状态
        service.$eyesNotDetected
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak service] notDetected in
                guard let self = self else { return }

                if notDetected && !self.hasShownEyeDetectionAlert {
                    let reason = service?.lastDetectionFailureReason ?? "Unknown"
                    self.showEyeDetectionAlert(reason: reason)
                } else if !notDetected {
                    self.dismissEyeDetectionAlert()
                    // 重置标志，允许下次检测失败时再次显示提醒
                    self.hasShownEyeDetectionAlert = false
                }
            }
            .store(in: &eyeTrackingCancelBag)
    }

    // MARK: - Eye Detection Alert

    private func showEyeDetectionAlert(reason: String) {
        // 避免重复显示
        if eyeDetectionAlertWindow != nil {
            return
        }

        hasShownEyeDetectionAlert = true

        let reasonText: String
        switch reason {
        case "No face detected":
            reasonText = "未检测到人脸，请确保摄像头能看到您的面部"
        case "Multiple faces detected":
            reasonText = "检测到多张人脸，请确保只有您在摄像头前"
        case "No face landmarks detected":
            reasonText = "无法识别面部特征，请调整光线或距离"
        case "Eyes not detected":
            reasonText = "无法识别眼睛，请确保眼睛没有被遮挡"
        default:
            reasonText = "无法检测到眼睛: \(reason)"
        }

        let window = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 350, height: 150),
            styleMask: [.titled, .closable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        window.title = "眼睛检测提示"
        window.level = .floating
        window.isFloatingPanel = true

        let contentView = NSHostingView(rootView: EyeDetectionAlertView(
            message: reasonText,
            onDismiss: { [weak self] in
                self?.dismissEyeDetectionAlert()
            },
            onRetry: { [weak self] in
                self?.hasShownEyeDetectionAlert = false
                self?.dismissEyeDetectionAlert()
            }
        ))
        window.contentView = contentView

        // 定位到屏幕右上角
        if let screenFrame = NSScreen.main?.visibleFrame {
            let xPosition = screenFrame.maxX - window.frame.width - 20
            let yPosition = screenFrame.maxY - 20
            window.setFrameTopLeftPoint(NSPoint(x: xPosition, y: yPosition))
        }

        window.makeKeyAndOrderFront(nil)
        eyeDetectionAlertWindow = window
    }

    private func dismissEyeDetectionAlert() {
        eyeDetectionAlertWindow?.close()
        eyeDetectionAlertWindow = nil
    }

    // MARK: - Cleanup

    func prepareForAppTermination() {
        print("Preparing StatusBarController for app termination")

        fadeDelayWorkItem?.cancel()
        fadeDelayWorkItem = nil

        eyeTrackingCancelBag.removeAll()

        postureService.eyeTrackingService = nil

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

// MARK: - Eye Detection Alert View

struct EyeDetectionAlertView: View {
    let message: String
    let onDismiss: () -> Void
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Image(systemName: "eye.slash.fill")
                    .font(.title)
                    .foregroundColor(.orange)
                Text("眼睛检测问题")
                    .font(.headline)
            }

            Text(message)
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 12) {
                Button("知道了") {
                    onDismiss()
                }
                .buttonStyle(.bordered)

                Button("重试检测") {
                    onRetry()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding()
        .frame(width: 320)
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
